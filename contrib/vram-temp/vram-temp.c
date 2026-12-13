/*
 * vram-temp - read GDDR6/GDDR6X memory temperature on NVIDIA GPUs from Linux.
 *
 * Reads the same reverse-engineered sensor registers the `gddr6` tool uses.
 * Needs root (or CAP_SYS_RAWIO) because it maps the GPU's BAR0 through
 * /dev/mem, which also requires the kernel boot parameter iomem=relaxed.
 *
 * Usage:
 *   vram-temp                one reading, plain integer °C on stdout
 *   vram-temp --json         one reading as {"vram_c":44,"junction_c":52}
 *   vram-temp --watch[=SEC]  repeat every SEC seconds (default 1)
 *   vram-temp --help
 *
 * Exit: 0 reading available, 1 no readable sensor/GPU, 2 usage error.
 */
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

#define SYSFS_PCI "/sys/bus/pci/devices"
#define PAGE_SZ   4096u

/* BAR0 register offsets (Ada/Ampere GDDR6X, from the gddr6 project). */
#define OFF_VRAM      0x0000E2A8u
#define OFF_JUNCTION  0x0002046Cu
#define OFF_VRAM_GA104 0x0000EE50u

struct gpu {
    char bdf[64];
    unsigned dev_id;
    uint64_t bar0;
    uint32_t vram_off;
};

static const struct {
    unsigned dev_id;
    uint32_t off;
} known[] = {
    /* Ada GDDR6X */
    { 0x2684, OFF_VRAM }, { 0x2685, OFF_VRAM }, { 0x2702, OFF_VRAM },
    { 0x2704, OFF_VRAM }, { 0x2705, OFF_VRAM }, { 0x2782, OFF_VRAM },
    { 0x2783, OFF_VRAM }, { 0x2786, OFF_VRAM }, { 0x2860, OFF_VRAM },
    { 0x28e0, OFF_VRAM }, { 0x28a0, OFF_VRAM },
    /* Ampere GDDR6X */
    { 0x2203, OFF_VRAM }, { 0x2204, OFF_VRAM }, { 0x2208, OFF_VRAM },
    { 0x2206, OFF_VRAM }, { 0x2216, OFF_VRAM },
    /* GA104 GDDR6 */
    { 0x2484, OFF_VRAM_GA104 }, { 0x2488, OFF_VRAM_GA104 },
    /* Pro / workstation GDDR6 */
    { 0x2531, OFF_VRAM }, { 0x2571, OFF_VRAM }, { 0x24b0, OFF_VRAM },
    { 0x2232, OFF_VRAM }, { 0x2231, OFF_VRAM }, { 0x26b1, OFF_VRAM },
    { 0x27b8, OFF_VRAM }, { 0x26b9, OFF_VRAM }, { 0x2236, OFF_VRAM },
};

static int read_hex(const char *path, unsigned *out)
{
    FILE *f = fopen(path, "re");
    if (!f) return -1;
    int ok = fscanf(f, "%x", out) == 1;
    fclose(f);
    return ok ? 0 : -1;
}

static int read_bar0(const char *bdf, uint64_t *out)
{
    char path[256];
    snprintf(path, sizeof(path), SYSFS_PCI "/%.64s/resource", bdf);
    FILE *f = fopen(path, "re");
    if (!f) return -1;
    unsigned long start = 0;
    int ok = fscanf(f, "%lx", &start) == 1;
    fclose(f);
    if (!ok || start == 0) return -1;
    *out = start;
    return 0;
}

static unsigned known_offset(unsigned id, int *found)
{
    for (size_t i = 0; i < sizeof(known) / sizeof(known[0]); i++) {
        if (known[i].dev_id == id) {
            *found = 1;
            return known[i].off;
        }
    }
    *found = 0;
    return OFF_VRAM;
}

static int find_gpu(struct gpu *g)
{
    DIR *d = opendir(SYSFS_PCI);
    if (!d) return -1;

    struct gpu fallback;
    memset(&fallback, 0, sizeof(fallback));
    int have_fallback = 0, have_known = 0;
    struct dirent *ent;

    while ((ent = readdir(d))) {
        if (strncmp(ent->d_name, "0000:", 5) != 0) continue;

        char path[256];
        unsigned vendor, class;
        snprintf(path, sizeof(path), SYSFS_PCI "/%.64s/vendor", ent->d_name);
        if (read_hex(path, &vendor) != 0 || vendor != 0x10de) continue;
        snprintf(path, sizeof(path), SYSFS_PCI "/%.64s/class", ent->d_name);
        if (read_hex(path, &class) != 0 || (class >> 16) != 0x03) continue;

        unsigned dev_id;
        snprintf(path, sizeof(path), SYSFS_PCI "/%.64s/device", ent->d_name);
        if (read_hex(path, &dev_id) != 0) continue;

        uint64_t bar0;
        if (read_bar0(ent->d_name, &bar0) != 0) continue;

        int is_known = 0;
        uint32_t off = known_offset(dev_id, &is_known);

        struct gpu cand;
        memset(&cand, 0, sizeof(cand));
        snprintf(cand.bdf, sizeof(cand.bdf), "%.63s", ent->d_name);
        cand.dev_id = dev_id;
        cand.bar0 = bar0;
        cand.vram_off = off;

        if (is_known) {
            *g = cand;
            have_known = 1;
            break;
        }
        if (!have_fallback) {
            fallback = cand;
            have_fallback = 1;
        }
    }
    closedir(d);

    if (have_known) return 0;
    if (have_fallback) { *g = fallback; return 0; }
    return -1;
}

static int read_reg(int fd, uint64_t bar0, uint32_t off, uint32_t *val)
{
    uint64_t phys = bar0 + off;
    uint64_t base = phys & ~(uint64_t)(PAGE_SZ - 1);
    void *m = mmap(NULL, PAGE_SZ, PROT_READ, MAP_SHARED, fd, (off_t)base);
    if (m == MAP_FAILED) return -1;
    *val = *(volatile uint32_t *)((char *)m + (phys - base));
    munmap(m, PAGE_SZ);
    return 0;
}

static int decode_vram(uint32_t raw, int *c)
{
    if (raw == 0xffffffffu) return -1;
    unsigned v = raw & 0xfffu;
    if (v == 0) return -1;               /* powered down / unavailable */
    unsigned t = v / 0x20u;
    if (t >= 127u) return -1;
    *c = (int)t;
    return 0;
}

static int decode_junction(uint32_t raw, int *c)
{
    if (raw == 0xffffffffu) return -1;
    unsigned t = (raw >> 8) & 0xffu;
    if (t == 0 || t >= 127u) return -1;
    *c = (int)t;
    return 0;
}

struct reading {
    int have_vram, vram_c;
    int have_junction, junction_c;
};

static int sample(int fd, const struct gpu *g, struct reading *r)
{
    uint32_t raw;
    memset(r, 0, sizeof(*r));
    if (read_reg(fd, g->bar0, g->vram_off, &raw) == 0)
        r->have_vram = decode_vram(raw, &r->vram_c) == 0;
    if (read_reg(fd, g->bar0, OFF_JUNCTION, &raw) == 0)
        r->have_junction = decode_junction(raw, &r->junction_c) == 0;
    return (r->have_vram || r->have_junction) ? 0 : -1;
}

static void emit(const struct reading *r, int json)
{
    if (json) {
        printf("{\"vram_c\":");
        if (r->have_vram) printf("%d", r->vram_c); else printf("null");
        printf(",\"junction_c\":");
        if (r->have_junction) printf("%d", r->junction_c); else printf("null");
        printf("}\n");
    } else if (r->have_vram) {
        printf("%d\n", r->vram_c);
    } else if (r->have_junction) {
        printf("%d\n", r->junction_c);
    }
    fflush(stdout);
}

static void usage(FILE *f)
{
    fprintf(f,
        "usage: vram-temp [--json] [--watch[=SECONDS]] [--once]\n"
        "  --json          print {\"vram_c\":..,\"junction_c\":..}\n"
        "  --watch[=N]     repeat every N seconds (default 1)\n"
        "  --once          single reading (default)\n"
        "Reads NVIDIA GDDR6/GDDR6X memory temperature; needs root.\n");
}

int main(int argc, char **argv)
{
    int json = 0, watch = 0;
    double interval = 1.0;

    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--json") == 0) {
            json = 1;
        } else if (strcmp(argv[i], "--once") == 0) {
            watch = 0;
        } else if (strcmp(argv[i], "--watch") == 0) {
            watch = 1;
        } else if (strncmp(argv[i], "--watch=", 8) == 0) {
            watch = 1;
            char *end = NULL;
            double v = strtod(argv[i] + 8, &end);
            if (!end || *end != '\0' || v <= 0 || v > 3600) {
                fprintf(stderr, "vram-temp: bad interval\n");
                return 2;
            }
            interval = v;
        } else if (strcmp(argv[i], "--help") == 0 || strcmp(argv[i], "-h") == 0) {
            usage(stdout);
            return 0;
        } else {
            fprintf(stderr, "vram-temp: unknown argument '%s'\n", argv[i]);
            usage(stderr);
            return 2;
        }
    }

    struct gpu g;
    if (find_gpu(&g) != 0) {
        fprintf(stderr, "vram-temp: no supported NVIDIA GPU found\n");
        return 1;
    }

    int fd = open("/dev/mem", O_RDONLY | O_SYNC);
    if (fd < 0) {
        fprintf(stderr, "vram-temp: cannot open /dev/mem: %s\n", strerror(errno));
        fprintf(stderr, "vram-temp: run as root (sudo) and boot with iomem=relaxed\n");
        return 1;
    }

    struct reading r;
    if (!watch) {
        int rc = sample(fd, &g, &r);
        close(fd);
        if (rc != 0) {
            fprintf(stderr, "vram-temp: sensor not readable on %s\n", g.bdf);
            return 1;
        }
        emit(&r, json);
        return 0;
    }

    for (;;) {
        sample(fd, &g, &r);
        emit(&r, json);
        struct timespec ts;
        ts.tv_sec = (time_t)interval;
        ts.tv_nsec = (long)((interval - (double)ts.tv_sec) * 1e9);
        nanosleep(&ts, NULL);
    }
}
