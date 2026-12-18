#pragma once
#include <sys/types.h>

int rd_spawn(pid_t *pid, const char *shell, const char *flags, const char *script,
             const char *directory, int output, int terminal, char *const environment[]);
int rd_open_terminal(int *master, int *slave, unsigned short rows, unsigned short columns);
int rd_terminal_mode(int master);
ssize_t rd_write_hidden(int master, const char *bytes, size_t count);
int rd_wait_for_exit(pid_t pid);
int rd_reap(pid_t pid, int *exit_code, int *signal_number);
