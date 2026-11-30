/*
 * peek32: one 32-bit read of a physical address, through /dev/mem.
 *
 * Read-only by construction: /dev/mem is opened O_RDONLY, the page is mapped
 * PROT_READ, and the only access is one volatile 32-bit load.  arm64 maps a
 * non-RAM page of /dev/mem as Device-nGnRnE, so the load reaches the bus once.
 *
 * Output, one line on stdout:
 *   0x14d40000 0x00000000          the load completed, value read
 *   0x14d40000 BUSERR code=N       the load ended in SIGBUS (an external abort
 *                                  reported synchronously); exit status 3
 *   0x14d40000 SEGV code=N         exit status 4
 *
 * An external abort reported asynchronously (SError) is not seen here: the
 * arm64 kernel panics on it.  The caller logs and syncs before each call.
 *
 * Build (Mac): zig cc -target aarch64-linux-musl -static -O2 -o peek32 peek32.c
 * Usage: peek32 ADDR          ADDR in hex, a multiple of 4
 */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

static uint32_t target;

/* Async-signal-safe: fixed buffer, write(2), _exit(2). */
static void on_fault(int sig, siginfo_t *si, void *ctx)
{
	static const char hex[] = "0123456789abcdef";
	const char *kind = sig == SIGBUS ? " BUSERR code=" : " SEGV code=";
	char buf[48];
	char *p = buf;
	int i;

	(void)ctx;
	*p++ = '0';
	*p++ = 'x';
	for (i = 7; i >= 0; i--)
		*p++ = hex[(target >> (i * 4)) & 0xf];
	while (*kind)
		*p++ = *kind++;
	*p++ = (char)('0' + (si->si_code >= 0 && si->si_code <= 9 ? si->si_code : 0));
	*p++ = '\n';
	(void)!write(1, buf, (size_t)(p - buf));
	_exit(sig == SIGBUS ? 3 : 4);
}

int main(int argc, char **argv)
{
	struct sigaction sa;
	unsigned long addr;
	char *end;
	void *page;
	uint32_t value;
	int fd;

	if (argc != 2) {
		fprintf(stderr, "usage: %s ADDR\n", argv[0]);
		return 2;
	}
	errno = 0;
	addr = strtoul(argv[1], &end, 16);
	if (errno || *end || (addr & 3) || addr > 0xfffffffcUL) {
		fprintf(stderr, "peek32: bad address %s\n", argv[1]);
		return 2;
	}
	target = (uint32_t)addr;

	memset(&sa, 0, sizeof(sa));
	sa.sa_sigaction = on_fault;
	sa.sa_flags = SA_SIGINFO;
	sigaction(SIGBUS, &sa, NULL);
	sigaction(SIGSEGV, &sa, NULL);

	fd = open("/dev/mem", O_RDONLY | O_SYNC);
	if (fd < 0) {
		perror("peek32: /dev/mem");
		return 1;
	}
	page = mmap(NULL, 0x1000, PROT_READ, MAP_SHARED, fd, (off_t)(addr & ~0xfffUL));
	if (page == MAP_FAILED) {
		perror("peek32: mmap");
		return 1;
	}

	value = *(volatile uint32_t *)((volatile char *)page + (addr & 0xfff));

	printf("0x%08lx 0x%08x\n", addr, value);
	fflush(stdout);
	return 0;
}
