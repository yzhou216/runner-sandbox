# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs dumpcap in a build with a preloaded SIGSEGV handler that prints a
# backtrace, then fails on purpose to keep the log
p:
p.runCommandCC "dumpcap-debug"
  {
    nativeBuildInputs = [ p.wireshark-cli ];
    sandboxProbe = "sbwire-debug3";
  }
  ''
    set +e
    cat > crash.c <<'EOC'
    #include <execinfo.h>
    #include <signal.h>
    #include <stdio.h>
    #include <stdlib.h>
    #include <unistd.h>
    #include <string.h>
    static void handler(int sig, siginfo_t *si, void *uc)
    {
    	void *bt[64];
    	int n = backtrace(bt, 64);
    	char msg[64];
    	int l = snprintf(msg, sizeof msg, "CRASH sig=%d addr=%p\n", sig, si->si_addr);
    	write(2, msg, l);
    	backtrace_symbols_fd(bt, n, 2);
    	_exit(139);
    }
    __attribute__((constructor)) static void init(void)
    {
    	struct sigaction sa;
    	memset(&sa, 0, sizeof sa);
    	sa.sa_sigaction = handler;
    	sa.sa_flags = SA_SIGINFO;
    	sigaction(SIGSEGV, &sa, 0);
    	sigaction(SIGBUS, &sa, 0);
    	sigaction(SIGABRT, &sa, 0);
    }
    EOC
    cc -dynamiclib -o crash.dylib crash.c || echo "cc failed"
    echo "--- dumpcap -D with handler"
    DYLD_INSERT_LIBRARIES=$PWD/crash.dylib dumpcap -D 2>&1 | head -60
    echo "--- dumpcap -D without handler"
    dumpcap -D; echo "rc=$?"
    exit 1
  ''
