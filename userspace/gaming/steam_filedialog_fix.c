#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <link.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

#define SHIM_PATH "/home/mobian/.local/lib/steam_filedialog_fix.so"
#define SHIM_BASENAME "steam_filedialog_fix.so"
#define LOG_PATH "/tmp/steam_filedialog_fix.log"
#define VGUI_OPEN_FILE_DIALOG_SLOT 175
#define ARM64_MOV_W0_0 0x52800000U
#define ARM64_RET 0xd65f03c0U

typedef void *(*dlopen_fn)(const char *, int);

static pthread_mutex_t g_init_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_mutex_t g_patch_lock = PTHREAD_MUTEX_INITIALIZER;
static int g_initialized = 0;
static int g_active = 0;
static dlopen_fn g_real_dlopen = NULL;
static int patch_vgui2_vtables(void);

static void log_msg(const char *fmt, ...) __attribute__((format(printf, 1, 2)));

static void log_msg(const char *fmt, ...) {
    FILE *fp = fopen(LOG_PATH, "a");
    if (!fp) {
        return;
    }
    va_list ap;
    va_start(ap, fmt);
    fprintf(fp, "[pid=%d] ", (int)getpid());
    vfprintf(fp, fmt, ap);
    fputc('\n', fp);
    va_end(ap);
    fclose(fp);
}

static bool is_target_process(void) {
    if (getenv("STEAM_FILEDIALOG_FIX_FORCE") != NULL) {
        return true;
    }
    char exe_path[4096];
    ssize_t n = readlink("/proc/self/exe", exe_path, sizeof(exe_path) - 1);
    if (n <= 0) {
        return false;
    }
    exe_path[n] = '\0';
    const char *base = strrchr(exe_path, '/');
    base = base ? base + 1 : exe_path;
    return strcmp(base, "steam") == 0;
}

static void strip_self_from_ld_preload(void) {
    if (getenv("STEAM_FILEDIALOG_FIX_KEEP_PRELOAD") != NULL) {
        return;
    }
    const char *preload = getenv("LD_PRELOAD");
    if (!preload || preload[0] == '\0') {
        return;
    }

    size_t len = strlen(preload);
    char *copy = malloc(len + 1);
    char *out = malloc(len + 1);
    if (!copy || !out) {
        free(copy);
        free(out);
        return;
    }
    memcpy(copy, preload, len + 1);
    out[0] = '\0';

    size_t out_len = 0;
    char *saveptr = NULL;
    for (char *tok = strtok_r(copy, ": ", &saveptr); tok != NULL;
         tok = strtok_r(NULL, ": ", &saveptr)) {
        if (strcmp(tok, SHIM_PATH) == 0 || strcmp(tok, SHIM_BASENAME) == 0 ||
            strstr(tok, "/" SHIM_BASENAME) != NULL) {
            continue;
        }
        size_t tlen = strlen(tok);
        if (out_len > 0) {
            out[out_len++] = ':';
        }
        memcpy(out + out_len, tok, tlen);
        out_len += tlen;
        out[out_len] = '\0';
    }

    if (out_len == 0) {
        unsetenv("LD_PRELOAD");
    } else {
        setenv("LD_PRELOAD", out, 1);
    }

    free(copy);
    free(out);
}

static void ensure_init(void) {
    if (__atomic_load_n(&g_initialized, __ATOMIC_ACQUIRE)) {
        return;
    }
    pthread_mutex_lock(&g_init_lock);
    if (!g_initialized) {
        g_real_dlopen = (dlopen_fn)dlsym(RTLD_NEXT, "dlopen");
        g_active = is_target_process() ? 1 : 0;
        if (g_active) {
            strip_self_from_ld_preload();
        }
        __atomic_store_n(&g_initialized, 1, __ATOMIC_RELEASE);
    }
    pthread_mutex_unlock(&g_init_lock);
}

static void *watcher_thread(void *arg) {
    (void)arg;
    int patched = 0;
    for (int i = 0; i < 150; i++) {
        usleep(200000);
        patched = patch_vgui2_vtables();
        if (patched >= 2) {
            break;
        }
    }
    log_msg("Watcher done (%d/2 patched)", patched);
    return NULL;
}

__attribute__((constructor)) static void shim_ctor(void) {
    ensure_init();
    if (g_active) {
        log_msg("Shim loaded in pid=%d", (int)getpid());
        int patched = patch_vgui2_vtables();
        if (patched < 2) {
            pthread_t tid;
            pthread_attr_t attr;
            if (pthread_attr_init(&attr) == 0) {
                pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
                if (pthread_create(&tid, &attr, watcher_thread, NULL) != 0) {
                    log_msg("Failed to spawn watcher thread: %s", strerror(errno));
                }
                pthread_attr_destroy(&attr);
            }
        }
    }
}

static void append_str(char **buf, size_t *len, size_t *cap, const char *s) {
    size_t slen = strlen(s);
    if (*len + slen + 1 > *cap) {
        size_t new_cap = (*cap == 0) ? 256 : *cap;
        while (*len + slen + 1 > new_cap) {
            new_cap *= 2;
        }
        char *nb = realloc(*buf, new_cap);
        if (!nb) {
            return;
        }
        *buf = nb;
        *cap = new_cap;
    }
    memcpy(*buf + *len, s, slen);
    *len += slen;
    (*buf)[*len] = '\0';
}

static void append_char(char **buf, size_t *len, size_t *cap, char c) {
    if (*len + 2 > *cap) {
        size_t new_cap = (*cap == 0) ? 256 : *cap * 2;
        char *nb = realloc(*buf, new_cap);
        if (!nb) {
            return;
        }
        *buf = nb;
        *cap = new_cap;
    }
    (*buf)[(*len)++] = c;
    (*buf)[*len] = '\0';
}

/* Convert Steam's double-NUL filter list ("Name\0*.a;*.b\0...\0\0") to KDE format. */
static char *build_kde_filter(const char *pchFilters) {
    if (!pchFilters || pchFilters[0] == '\0') {
        return NULL;
    }
    char *out = NULL;
    size_t len = 0, cap = 0;
    const char *p = pchFilters;
    bool first = true;

    while (*p != '\0') {
        const char *name = p;
        p += strlen(name) + 1;
        if (*p == '\0') {
            break;
        }
        const char *pats = p;
        p += strlen(pats) + 1;

        if (!first) {
            append_char(&out, &len, &cap, '\n');
        }
        first = false;
        append_str(&out, &len, &cap, name);
        append_str(&out, &len, &cap, " (");
        for (const char *q = pats; *q != '\0'; q++) {
            append_char(&out, &len, &cap, (*q == ';') ? ' ' : *q);
        }
        append_char(&out, &len, &cap, ')');
    }
    return out;
}

static int run_dialog_exec(const char *exe, char *const argv[], char *out, size_t out_sz, int *out_status) {
    int pipefd[2];
    if (pipe(pipefd) != 0) {
        return -1;
    }

    pid_t pid = fork();
    if (pid < 0) {
        close(pipefd[0]);
        close(pipefd[1]);
        return -1;
    }

    if (pid == 0) {
        close(pipefd[0]);
        if (dup2(pipefd[1], STDOUT_FILENO) < 0) {
            _exit(127);
        }
        close(pipefd[1]);

        int devnull = open("/dev/null", O_WRONLY);
        if (devnull >= 0) {
            dup2(devnull, STDERR_FILENO);
            if (devnull > STDERR_FILENO) {
                close(devnull);
            }
        }

        unsetenv("LD_PRELOAD");
        unsetenv("LD_LIBRARY_PATH");
        unsetenv("STEAM_RUNTIME");
        unsetenv("STEAM_ZENITY");

        execv(exe, argv);
        _exit(127);
    }

    close(pipefd[1]);
    size_t total = 0;
    while (total + 1 < out_sz) {
        ssize_t r = read(pipefd[0], out + total, out_sz - 1 - total);
        if (r > 0) {
            total += (size_t)r;
        } else if (r == 0) {
            break;
        } else if (errno != EINTR) {
            break;
        }
    }
    char drain[256];
    while (1) {
        ssize_t r = read(pipefd[0], drain, sizeof(drain));
        if (r == 0 || (r < 0 && errno != EINTR)) {
            break;
        }
    }
    close(pipefd[0]);

    out[total] = '\0';
    while (total > 0 && (out[total - 1] == '\n' || out[total - 1] == '\r')) {
        out[--total] = '\0';
    }

    int status = 0;
    pid_t w;
    do {
        w = waitpid(pid, &status, 0);
    } while (w < 0 && errno == EINTR);

    if (w < 0) {
        *out_status = (errno == ECHILD && total > 0) ? 0 : -1;
        return (errno == ECHILD && total > 0) ? 0 : -1;
    }
    *out_status = status;
    return 0;
}

static bool run_kdialog_or_cmd(const char *cmd, const char *title, const char *start_path,
                               const char *kde_filter, bool dir_mode, bool save_mode,
                               char *out, size_t out_sz, bool *launch_failed) {
    *launch_failed = false;
    char *argv[8];
    int idx = 0;
    argv[idx++] = (char *)cmd;
    argv[idx++] = "--title";
    argv[idx++] = (char *)title;
    if (dir_mode) {
        argv[idx++] = "--getexistingdirectory";
        argv[idx++] = (char *)start_path;
    } else if (save_mode) {
        argv[idx++] = "--getsavefilename";
        argv[idx++] = (char *)start_path;
        if (kde_filter && kde_filter[0] != '\0') {
            argv[idx++] = (char *)kde_filter;
        }
    } else {
        argv[idx++] = "--getopenfilename";
        argv[idx++] = (char *)start_path;
        if (kde_filter && kde_filter[0] != '\0') {
            argv[idx++] = (char *)kde_filter;
        }
    }
    argv[idx] = NULL;

    int status = 0;
    if (run_dialog_exec(cmd, argv, out, out_sz, &status) != 0) {
        *launch_failed = true;
        out[0] = '\0';
        return false;
    }
    if (WIFEXITED(status)) {
        int code = WEXITSTATUS(status);
        if (code == 0 && out[0] != '\0') {
            return true;
        }
        if (code == 126 || code == 127) {
            *launch_failed = true;
        }
        out[0] = '\0';
        return false;
    }
    if (WIFSIGNALED(status)) {
        *launch_failed = true;
    }
    out[0] = '\0';
    return false;
}

static bool run_zenity(const char *title, const char *start_path, const char *pchFilters,
                       bool dir_mode, bool save_mode, char *out, size_t out_sz) {
    char title_arg[512];
    char file_arg[4200];
    snprintf(title_arg, sizeof(title_arg), "--title=%s", title);

    if (dir_mode) {
        size_t slen = strlen(start_path);
        if (slen > 0 && start_path[slen - 1] == '/') {
            snprintf(file_arg, sizeof(file_arg), "--filename=%s", start_path);
        } else {
            snprintf(file_arg, sizeof(file_arg), "--filename=%s/", start_path);
        }
    } else {
        snprintf(file_arg, sizeof(file_arg), "--filename=%s", start_path);
    }

    int max_args = 16;
    char **argv = calloc((size_t)max_args, sizeof(char *));
    char **allocs = calloc((size_t)max_args, sizeof(char *));
    int n_allocs = 0;
    int idx = 0;

    argv[idx++] = "/usr/bin/zenity";
    argv[idx++] = "--file-selection";
    if (dir_mode) {
        argv[idx++] = "--directory";
    } else if (save_mode) {
        argv[idx++] = "--save";
    }
    argv[idx++] = title_arg;
    argv[idx++] = file_arg;

    if (!dir_mode && pchFilters && pchFilters[0] != '\0') {
        const char *p = pchFilters;
        while (*p != '\0') {
            const char *name = p;
            p += strlen(name) + 1;
            if (*p == '\0') {
                break;
            }
            const char *pats = p;
            p += strlen(pats) + 1;

            if (idx + 2 >= max_args) {
                max_args *= 2;
                char **na = realloc(argv, (size_t)max_args * sizeof(char *));
                char **nal = realloc(allocs, (size_t)max_args * sizeof(char *));
                if (!na || !nal) {
                    if (na) argv = na;
                    if (nal) allocs = nal;
                    break;
                }
                argv = na;
                allocs = nal;
            }

            char *farg = NULL;
            size_t flen = 0, fcap = 0;
            append_str(&farg, &flen, &fcap, "--file-filter=");
            append_str(&farg, &flen, &fcap, name);
            append_str(&farg, &flen, &fcap, " | ");
            for (const char *q = pats; *q != '\0'; q++) {
                append_char(&farg, &flen, &fcap, (*q == ';') ? ' ' : *q);
            }
            if (farg) {
                argv[idx++] = farg;
                allocs[n_allocs++] = farg;
            }
        }
    }
    argv[idx] = NULL;

    int status = 0;
    int rc = run_dialog_exec("/usr/bin/zenity", argv, out, out_sz, &status);

    for (int i = 0; i < n_allocs; i++) {
        free(allocs[i]);
    }
    free(allocs);
    free(argv);

    if (rc == 0 && WIFEXITED(status) && WEXITSTATUS(status) == 0 && out[0] != '\0') {
        return true;
    }
    out[0] = '\0';
    return false;
}

static bool hooked_open_file_dialog(
    void *this_surface,
    const char *pchTitle,
    const char *pchInitialFile,
    const char *pchFilters,
    char *pchOutPath,
    int cchOutPath,
    bool bSaveMode
) {
    (void)this_surface;
    if (!pchOutPath || cchOutPath <= 0) {
        return false;
    }
    pchOutPath[0] = '\0';

    bool save_mode = bSaveMode;
    bool dir_mode = !save_mode && (!pchFilters || pchFilters[0] == '\0');
    const char *title = (pchTitle && pchTitle[0] != '\0') ? pchTitle : "Select";

    const char *home = getenv("HOME");
    if (!home || home[0] == '\0') {
        home = "/";
    }

    const char *start_path = home;
    if (pchInitialFile && pchInitialFile[0] != '\0') {
        if (!dir_mode || access(pchInitialFile, F_OK) == 0) {
            start_path = pchInitialFile;
        }
    }

    char *kde_filter = dir_mode ? NULL : build_kde_filter(pchFilters);
    const char *test_cmd = getenv("STEAM_FILEDIALOG_TEST_CMD");
    bool ok = false;

    if (test_cmd && test_cmd[0] != '\0') {
        bool launch_failed = false;
        ok = run_kdialog_or_cmd(test_cmd, title, start_path, kde_filter,
                                dir_mode, save_mode, pchOutPath, (size_t)cchOutPath,
                                &launch_failed);
    } else {
        bool try_zenity = true;
        if (access("/usr/bin/kdialog", X_OK) == 0) {
            bool launch_failed = false;
            ok = run_kdialog_or_cmd("/usr/bin/kdialog", title, start_path, kde_filter,
                                    dir_mode, save_mode, pchOutPath, (size_t)cchOutPath,
                                    &launch_failed);
            try_zenity = launch_failed;
        }
        if (try_zenity && access("/usr/bin/zenity", X_OK) == 0) {
            ok = run_zenity(title, start_path, pchFilters, dir_mode, save_mode,
                            pchOutPath, (size_t)cchOutPath);
        }
    }

    free(kde_filter);

    if (!ok) {
        pchOutPath[0] = '\0';
    }
    log_msg("OpenFileDialog(dir=%d, save=%d, title='%s', init='%s') -> '%s'",
            dir_mode ? 1 : 0, save_mode ? 1 : 0, title, start_path, pchOutPath);

    /* Return true even on cancel (pchOutPath == "") so CFallbackFileOpenDialog returns k_EResultOK. */
    return true;
}

typedef struct {
    uintptr_t start;
    uintptr_t end;
} mem_range_t;

static int phdr_patch_cb(struct dl_phdr_info *info, size_t size, void *data) {
    (void)size;
    int *patched_count = (int *)data;

    if (!info->dlpi_name || strstr(info->dlpi_name, "vgui2_s.so") == NULL) {
        return 0;
    }

    mem_range_t exec_segs[4];
    int n_exec = 0;
    mem_range_t read_segs[8];
    int n_read = 0;
    mem_range_t data_segs[4];
    int n_data = 0;
    mem_range_t relro = {0, 0};

    for (ElfW(Half) i = 0; i < info->dlpi_phnum; i++) {
        const ElfW(Phdr) *ph = &info->dlpi_phdr[i];
        uintptr_t seg_start = (uintptr_t)info->dlpi_addr + (uintptr_t)ph->p_vaddr;
        uintptr_t seg_end = seg_start + (uintptr_t)ph->p_memsz;

        if (ph->p_type == PT_LOAD) {
            if ((ph->p_flags & PF_X) && n_exec < 4) {
                exec_segs[n_exec++] = (mem_range_t){seg_start, seg_end};
            }
            if ((ph->p_flags & PF_R) && n_read < 8) {
                read_segs[n_read++] = (mem_range_t){seg_start, seg_end};
            }
            if ((ph->p_flags & PF_W) && n_data < 4) {
                data_segs[n_data++] = (mem_range_t){seg_start, seg_end};
            }
        } else if (ph->p_type == PT_GNU_RELRO) {
            relro = (mem_range_t){seg_start, seg_end};
        }
    }

    if (n_exec == 0 || n_read == 0 || n_data == 0) {
        log_msg("vgui2_s.so segments incomplete (exec=%d read=%d data=%d)", n_exec, n_read, n_data);
        return 1;
    }

    long pagesize = sysconf(_SC_PAGESIZE);
    if (pagesize <= 0) {
        pagesize = 4096;
    }

    const char *targets[2] = {"N4vgui13CLinuxSurfaceE", "18CSerializedSurface"};
    for (int t = 0; t < 2; t++) {
        const char *rtti_name = targets[t];
        size_t rtti_len = strlen(rtti_name);
        uintptr_t name_addr = 0;

        for (int r = 0; r < n_read && name_addr == 0; r++) {
            const uint8_t *base = (const uint8_t *)read_segs[r].start;
            size_t seg_sz = (size_t)(read_segs[r].end - read_segs[r].start);
            const uint8_t *cur = base;
            size_t rem = seg_sz;
            while (rem >= rtti_len + 1) {
                const uint8_t *hit = (const uint8_t *)memmem(cur, rem, rtti_name, rtti_len + 1);
                if (!hit) {
                    break;
                }
                if (hit == base || hit[-1] == '\0') {
                    name_addr = (uintptr_t)hit;
                    break;
                }
                size_t adv = (size_t)(hit - cur) + 1;
                cur += adv;
                rem -= adv;
            }
        }

        if (name_addr == 0) {
            log_msg("RTTI name '%s' not found in vgui2_s.so", rtti_name);
            continue;
        }

        for (int d = 0; d < n_data; d++) {
            uintptr_t ds = (data_segs[d].start + 7) & ~(uintptr_t)7;
            uintptr_t de = data_segs[d].end;
            for (uintptr_t ti_addr = ds; ti_addr + 16 <= de; ti_addr += 8) {
                if (*(const uintptr_t *)(ti_addr + 8) != name_addr) {
                    continue;
                }

                for (int d2 = 0; d2 < n_data; d2++) {
                    uintptr_t d2s = (data_segs[d2].start + 7) & ~(uintptr_t)7;
                    uintptr_t d2e = data_segs[d2].end;
                    for (uintptr_t vt_ti_addr = d2s; vt_ti_addr + 8 <= d2e; vt_ti_addr += 8) {
                        if (*(const uintptr_t *)vt_ti_addr != ti_addr) {
                            continue;
                        }
                        if (vt_ti_addr < d2s + 8 || *(const int64_t *)(vt_ti_addr - 8) != 0) {
                            continue;
                        }

                        void **vtable = (void **)(vt_ti_addr + 8);
                        if ((uintptr_t)&vtable[VGUI_OPEN_FILE_DIALOG_SLOT + 1] > d2e) {
                            continue;
                        }

                        uintptr_t fn = (uintptr_t)vtable[VGUI_OPEN_FILE_DIALOG_SLOT];
                        if (fn == (uintptr_t)&hooked_open_file_dialog) {
                            if (patched_count) {
                                (*patched_count)++;
                            }
                            continue;
                        }

                        bool in_exec = false;
                        for (int e = 0; e < n_exec; e++) {
                            if (fn >= exec_segs[e].start && fn + 8 <= exec_segs[e].end) {
                                in_exec = true;
                                break;
                            }
                        }
                        if (!in_exec) {
                            continue;
                        }

                        const uint32_t *insns = (const uint32_t *)fn;
                        if (insns[0] != ARM64_MOV_W0_0 || insns[1] != ARM64_RET) {
                            log_msg("%s vtable[%d] (%p) is not stub [0x%08x 0x%08x], skipping",
                                    rtti_name, VGUI_OPEN_FILE_DIALOG_SLOT, (void *)fn, insns[0], insns[1]);
                            continue;
                        }

                        uintptr_t slot_addr = (uintptr_t)&vtable[VGUI_OPEN_FILE_DIALOG_SLOT];
                        uintptr_t page_start = slot_addr & ~((uintptr_t)pagesize - 1);
                        uintptr_t page_end = page_start + (uintptr_t)pagesize;
                        void *page = (void *)page_start;

                        if (mprotect(page, (size_t)pagesize, PROT_READ | PROT_WRITE) != 0) {
                            log_msg("%s: mprotect RW failed: %s", rtti_name, strerror(errno));
                            continue;
                        }

                        __atomic_store_n(&vtable[VGUI_OPEN_FILE_DIALOG_SLOT],
                                         (void *)&hooked_open_file_dialog, __ATOMIC_RELEASE);

                        bool is_relro = (relro.start < relro.end) &&
                                        (page_start < relro.end && page_end > relro.start);
                        int restore_prot = is_relro ? PROT_READ : (PROT_READ | PROT_WRITE);
                        if (mprotect(page, (size_t)pagesize, restore_prot) != 0) {
                            log_msg("%s: mprotect restore failed: %s", rtti_name, strerror(errno));
                        }

                        if (patched_count) {
                            (*patched_count)++;
                        }
                        log_msg("Patched %s vtable[%d] (%p -> %p)",
                                rtti_name, VGUI_OPEN_FILE_DIALOG_SLOT, (void *)fn,
                                (void *)&hooked_open_file_dialog);
                    }
                }
            }
        }
    }

    return 1;
}

static int patch_vgui2_vtables(void) {
    int patched = 0;
    pthread_mutex_lock(&g_patch_lock);
    dl_iterate_phdr(phdr_patch_cb, &patched);
    pthread_mutex_unlock(&g_patch_lock);
    return patched;
}

void *dlopen(const char *filename, int flags) {
    ensure_init();
    if (!g_real_dlopen) {
        return NULL;
    }
    void *ret = g_real_dlopen(filename, flags);
    if (g_active && ret != NULL && filename != NULL && strstr(filename, "vgui2_s.so") != NULL) {
        log_msg("Tracked vgui2_s.so handle %p (%s)", ret, filename);
        patch_vgui2_vtables();
    }
    return ret;
}
