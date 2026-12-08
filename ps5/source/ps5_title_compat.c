/* POSIX functions the program and its libraries import that no module a title loads exports
 * (null at run time otherwise), and string functions whose libc copies allocate from a heap the
 * title's free() does not own. Kept local at link (tools/container/title.sh). */
#include <sys/types.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define LOCAL

/* FFmpeg's and libc++'s logging ask before colouring output: never a terminal. */
LOCAL int isatty(int fd) {
    (void)fd;
    errno = ENOTTY;
    return 0;
}

/* FFmpeg's and RADV's temporary files: the six X's replaced until a new file opens. */
LOCAL int mkstemp(char *template) {
    static unsigned counter;
    const size_t n = strlen(template);
    if (n < 6 || strcmp(template + n - 6, "XXXXXX") != 0) {
        errno = EINVAL;
        return -1;
    }
    for (int attempt = 0; attempt < 1000; ++attempt) {
        unsigned v = (unsigned)getpid() * 2654435761u + ++counter * 40503u;
        for (int i = 0; i < 6; ++i, v /= 36) template[n - 6 + i] = "0123456789abcdefghijklmnopqrstuvwxyz"[v % 36];
        const int fd = open(template, O_RDWR | O_CREAT | O_EXCL, 0600);
        if (fd >= 0 || errno != EEXIST) return fd;
    }
    errno = EEXIST;
    return -1;
}

/* Referenced by library code that is normally not reached (std::filesystem's link calls, SDL's
 * process launcher, the driver's and SDL's path lookups): each fails as POSIX lets it. */
LOCAL ssize_t readlink(const char *path, char *buffer, size_t size) {
    (void)path, (void)buffer, (void)size;
    errno = EINVAL;  /* not a symbolic link */
    return -1;
}
LOCAL int link(const char *from, const char *to) {
    (void)from, (void)to;
    errno = ENOSYS;
    return -1;
}
LOCAL int symlink(const char *target, const char *path) {
    (void)target, (void)path;
    errno = ENOSYS;
    return -1;
}
LOCAL long pathconf(const char *path, int name) {
    (void)path, (void)name;
    errno = EINVAL;  /* no limit known for the name */
    return -1;
}
/* The console's libc exports these, but the memory they return is from libc's own heap, and
 * the title's free is the platform's heap in direct memory (the link's --wrap=free): freeing
 * one there crashed inside mspace_free. Here they allocate with the title's malloc. */
LOCAL char *strdup(const char *s) {
    const size_t n = strlen(s) + 1;
    char *copy = malloc(n);
    return copy ? memcpy(copy, s, n) : NULL;
}
LOCAL char *strndup(const char *s, size_t limit) {
    size_t n = 0;
    while (n < limit && s[n]) ++n;
    char *copy = malloc(n + 1);
    if (!copy) return NULL;
    memcpy(copy, s, n);
    copy[n] = 0;
    return copy;
}
LOCAL int vasprintf(char **out, const char *format, va_list args) {
    va_list again;
    va_copy(again, args);
    const int n = vsnprintf(NULL, 0, format, again);
    va_end(again);
    *out = n < 0 ? NULL : malloc((size_t)n + 1);
    if (!*out) return -1;
    return vsnprintf(*out, (size_t)n + 1, format, args);
}
LOCAL int asprintf(char **out, const char *format, ...) {
    va_list args;
    va_start(args, format);
    const int n = vasprintf(out, format, args);
    va_end(args);
    return n;
}

LOCAL char *strcasestr(const char *haystack, const char *needle) {
    const size_t n = strlen(needle);
    if (!n) return (char *)haystack;
    for (; *haystack; ++haystack) {
        size_t i = 0;
        while (i < n && haystack[i] && tolower((unsigned char)haystack[i]) == tolower((unsigned char)needle[i])) ++i;
        if (i == n) return (char *)haystack;
    }
    return NULL;
}


/* Online play looks servers up by name: the platform's getaddrinfo does the work. */
LOCAL struct hostent *gethostbyname(const char *name) {
    static struct hostent host;
    static struct in_addr address;
    static char *addresses[2], *aliases[1], canonical[256];
    struct addrinfo hints, *found = NULL;
    memset(&hints, 0, sizeof hints);
    hints.ai_family = AF_INET;
    if (getaddrinfo(name, NULL, &hints, &found) != 0 || !found) return NULL;
    address = ((struct sockaddr_in *)found->ai_addr)->sin_addr;
    freeaddrinfo(found);
    snprintf(canonical, sizeof canonical, "%s", name);
    addresses[0] = (char *)&address;
    host.h_name = canonical;
    host.h_aliases = aliases;
    host.h_addrtype = AF_INET;
    host.h_length = sizeof address;
    host.h_addr_list = addresses;
    return &host;
}
/* Reverse lookups and error texts: only FFmpeg's network protocols ask, which the game never opens. */
LOCAL int getnameinfo(const struct sockaddr *address, socklen_t length, char *host, size_t host_size,
                      char *service, size_t service_size, int flags) {
    (void)address, (void)length, (void)host, (void)host_size, (void)service, (void)service_size, (void)flags;
    return EAI_FAIL;
}
LOCAL const char *gai_strerror(int code) {
    (void)code;
    return "name lookup failed";
}
