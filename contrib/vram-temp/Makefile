# Build/install the GDDR6/GDDR6X VRAM temperature helper.
#
#   make
#   sudo make install
#
# PREFIX must stay /usr/local for the sudoers rule installed by install.sh;
# change both together if you move it.

CC     ?= cc
CFLAGS ?= -O2 -Wall -Wextra
PREFIX ?= /usr/local

all: vram-temp

vram-temp: vram-temp.c
	$(CC) $(CFLAGS) -o $@ $<

install: vram-temp
	install -D -m 0755 vram-temp $(DESTDIR)$(PREFIX)/bin/vram-temp
	install -D -m 0644 vram-temp.c $(DESTDIR)$(PREFIX)/src/vram-temp/vram-temp.c

uninstall:
	rm -f $(DESTDIR)$(PREFIX)/bin/vram-temp
	rm -rf $(DESTDIR)$(PREFIX)/src/vram-temp

clean:
	rm -f vram-temp

.PHONY: all install uninstall clean
