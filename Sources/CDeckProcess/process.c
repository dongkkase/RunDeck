#include "CDeckProcess.h"
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>
#include <util.h>

#define CHECK(expression) do { error = (expression); if (error != 0) goto cleanup; } while (0)

int rd_open_terminal(int *master, int *slave, unsigned short rows, unsigned short columns) {
    struct winsize size = { .ws_row = rows, .ws_col = columns };
    if (openpty(master, slave, NULL, NULL, &size) < 0) return errno;
    if (fcntl(*master, F_SETFD, FD_CLOEXEC) < 0 ||
        fcntl(*slave, F_SETFD, FD_CLOEXEC) < 0 ||
        fcntl(*master, F_SETFL, O_NONBLOCK) < 0) {
        int error = errno;
        close(*master);
        close(*slave);
        return error;
    }
    return 0;
}

int rd_terminal_mode(int master) {
    struct termios settings;
    if (tcgetattr(master, &settings) < 0) return 0;
    return ((settings.c_lflag & ICANON) ? 0 : 1) | ((settings.c_lflag & ECHO) ? 0 : 2);
}

// Do not let the terminal driver echo a masked answer into the transcript.
ssize_t rd_write_hidden(int master, const char *bytes, size_t count) {
    struct termios previous;
    if (tcgetattr(master, &previous) < 0) return -1;
    struct termios hidden = previous;
    hidden.c_lflag &= ~(ECHO | ECHONL);
    int changed = hidden.c_lflag != previous.c_lflag;
    if (changed && tcsetattr(master, TCSANOW, &hidden) < 0) return -1;
    ssize_t sent;
    do {
        sent = write(master, bytes, count);
    } while (sent < 0 && errno == EINTR);
    if (changed) tcsetattr(master, TCSANOW, &previous);
    return sent;
}

int rd_spawn(pid_t *pid, const char *shell, const char *flags, const char *script,
             const char *directory, int output, int terminal, char *const environment[]) {
    posix_spawn_file_actions_t files;
    posix_spawnattr_t attributes;
    int error = posix_spawn_file_actions_init(&files);
    if (error != 0) return error;
    error = posix_spawnattr_init(&attributes);
    if (error != 0) {
        posix_spawn_file_actions_destroy(&files);
        return error;
    }

    sigset_t empty, defaults;
    sigemptyset(&empty);
    sigfillset(&defaults);
    sigdelset(&defaults, SIGKILL);
    sigdelset(&defaults, SIGSTOP);

    // A separate group lets Stop signal build tools and subprocesses together.
    short isolation = terminal >= 0 ? POSIX_SPAWN_SETSID : POSIX_SPAWN_SETPGROUP;
    CHECK(posix_spawnattr_setflags(&attributes, isolation |
          POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_CLOEXEC_DEFAULT));
    if (terminal < 0) CHECK(posix_spawnattr_setpgroup(&attributes, 0));
    CHECK(posix_spawnattr_setsigmask(&attributes, &empty));
    CHECK(posix_spawnattr_setsigdefault(&attributes, &defaults));
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
    if (__builtin_available(macOS 26.0, *)) {
        CHECK(posix_spawn_file_actions_addchdir(&files, directory));
    } else
#endif
    {
        CHECK(posix_spawn_file_actions_addchdir_np(&files, directory));
    }
    if (terminal >= 0) {
        char name[256];
        CHECK(ttyname_r(terminal, name, sizeof(name)));
        CHECK(posix_spawn_file_actions_addopen(&files, STDIN_FILENO, name, O_RDWR, 0));
        CHECK(posix_spawn_file_actions_adddup2(&files, STDIN_FILENO, STDOUT_FILENO));
        CHECK(posix_spawn_file_actions_adddup2(&files, STDIN_FILENO, STDERR_FILENO));
    } else {
        CHECK(posix_spawn_file_actions_addopen(&files, STDIN_FILENO, "/dev/null", O_RDONLY, 0));
        CHECK(posix_spawn_file_actions_adddup2(&files, output, STDOUT_FILENO));
        CHECK(posix_spawn_file_actions_adddup2(&files, output, STDERR_FILENO));
    }
    char *const arguments[] = { (char *)shell, (char *)flags, (char *)script, NULL };
    CHECK(posix_spawn(pid, shell, &files, &attributes, arguments, environment));

cleanup:
    posix_spawnattr_destroy(&attributes);
    posix_spawn_file_actions_destroy(&files);
    return error;
}

int rd_wait_for_exit(pid_t pid) {
    // Leave the pid reserved until the main actor has finished handling Stop.
    siginfo_t info;
    while (waitid(P_PID, (id_t)pid, &info, WEXITED | WNOWAIT) < 0) {
        if (errno != EINTR) return errno;
    }
    return 0;
}

int rd_reap(pid_t pid, int *exit_code, int *signal_number) {
    int status;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) return errno;
    }
    *exit_code = WIFEXITED(status) ? WEXITSTATUS(status) : -1;
    *signal_number = WIFSIGNALED(status) ? WTERMSIG(status) : 0;
    return 0;
}
