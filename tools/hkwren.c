#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <time.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include "wren.h"

static int g_argc;
static char **g_argv;   /* argumenty po nazwie skryptu */
static const char *g_script; /* sciezka skryptu glownego */

static const char *HKOS_SRC =
"class Sys {\n"
"  foreign static runRaw(cmd)\n"
"  foreign static captureRaw(cmd)\n"
"  foreign static getenv(name)\n"
"  foreign static exit(code)\n"
"  foreign static time()\n"
"  foreign static args()\n"
"  foreign static script()\n"
"  foreign static readFile(path)\n"
"  foreign static writeFile(path, content)\n"
"  foreign static appendFile(path, content)\n"
"  foreign static exists(path)\n"
"  foreign static isDir(path)\n"
"  foreign static chdir(path)\n"
"  foreign static cwd()\n"
"  foreign static readLine()\n"
"  foreign static isTTY()\n"
"}\n";

static int decode_status(int st) {
  if (st == -1) return 127;
  if (WIFEXITED(st)) return WEXITSTATUS(st);
  if (WIFSIGNALED(st)) return 128 + WTERMSIG(st);
  return 1;
}

static void sys_runRaw(WrenVM *vm) {
  const char *cmd = wrenGetSlotString(vm, 1);
  fflush(stdout); fflush(stderr);
  wrenSetSlotDouble(vm, 0, decode_status(system(cmd)));
}

static void sys_captureRaw(WrenVM *vm) {
  const char *cmd = wrenGetSlotString(vm, 1);
  fflush(stdout); fflush(stderr);
  FILE *p = popen(cmd, "r");
  size_t cap = 4096, len = 0;
  char *buf = malloc(cap);
  int status = 127;
  if (p) {
    size_t n;
    char tmp[4096];
    while ((n = fread(tmp, 1, sizeof tmp, p)) > 0) {
      if (len + n > cap) { while (len + n > cap) cap *= 2; buf = realloc(buf, cap); }
      memcpy(buf + len, tmp, n); len += n;
    }
    status = decode_status(pclose(p));
  }
  wrenEnsureSlots(vm, 3);
  wrenSetSlotNewList(vm, 0);
  wrenSetSlotDouble(vm, 1, status);
  wrenInsertInList(vm, 0, -1, 1);
  wrenSetSlotBytes(vm, 2, buf, len);
  wrenInsertInList(vm, 0, -1, 2);
  free(buf);
}

static void sys_getenv(WrenVM *vm) {
  const char *v = getenv(wrenGetSlotString(vm, 1));
  if (v) wrenSetSlotString(vm, 0, v); else wrenSetSlotNull(vm, 0);
}

static void sys_exit(WrenVM *vm) {
  fflush(stdout); fflush(stderr);
  exit((int)wrenGetSlotDouble(vm, 1));
}

static void sys_time(WrenVM *vm) { wrenSetSlotDouble(vm, 0, (double)time(NULL)); }

static void sys_args(WrenVM *vm) {
  wrenEnsureSlots(vm, 2);
  wrenSetSlotNewList(vm, 0);
  for (int i = 0; i < g_argc; i++) {
    wrenSetSlotString(vm, 1, g_argv[i]);
    wrenInsertInList(vm, 0, -1, 1);
  }
}

static void sys_script(WrenVM *vm) { wrenSetSlotString(vm, 0, g_script); }

static char *read_all(const char *path, size_t *outlen) {
  FILE *f = fopen(path, "rb");
  if (!f) return NULL;
  size_t cap = 8192, len = 0;
  char *buf = malloc(cap + 1);
  size_t n;
  while ((n = fread(buf + len, 1, cap - len, f)) > 0) {
    len += n;
    if (len == cap) { cap *= 2; buf = realloc(buf, cap + 1); }
  }
  fclose(f);
  buf[len] = 0;
  if (outlen) *outlen = len;
  return buf;
}

static void sys_readFile(WrenVM *vm) {
  size_t len; char *b = read_all(wrenGetSlotString(vm, 1), &len);
  if (!b) { wrenSetSlotNull(vm, 0); return; }
  wrenSetSlotBytes(vm, 0, b, len);
  free(b);
}

static void write_common(WrenVM *vm, const char *mode) {
  const char *path = wrenGetSlotString(vm, 1);
  int len; const char *data = wrenGetSlotBytes(vm, 2, &len);
  FILE *f = fopen(path, mode);
  if (!f) { wrenSetSlotBool(vm, 0, 0); return; }
  size_t w = fwrite(data, 1, (size_t)len, f);
  int ok = (fclose(f) == 0) && w == (size_t)len;
  wrenSetSlotBool(vm, 0, ok);
}
static void sys_writeFile(WrenVM *vm)  { write_common(vm, "wb"); }
static void sys_appendFile(WrenVM *vm) { write_common(vm, "ab"); }

static void sys_exists(WrenVM *vm) {
  struct stat st; wrenSetSlotBool(vm, 0, stat(wrenGetSlotString(vm, 1), &st) == 0);
}
static void sys_isDir(WrenVM *vm) {
  struct stat st;
  wrenSetSlotBool(vm, 0, stat(wrenGetSlotString(vm, 1), &st) == 0 && S_ISDIR(st.st_mode));
}
static void sys_chdir(WrenVM *vm) { wrenSetSlotBool(vm, 0, chdir(wrenGetSlotString(vm, 1)) == 0); }
static void sys_cwd(WrenVM *vm) {
  char b[4096]; if (getcwd(b, sizeof b)) wrenSetSlotString(vm, 0, b); else wrenSetSlotNull(vm, 0);
}
static void sys_readLine(WrenVM *vm) {
  char b[4096];
  fflush(stdout);
  if (!fgets(b, sizeof b, stdin)) { wrenSetSlotNull(vm, 0); return; }
  size_t n = strlen(b);
  while (n && (b[n-1] == '\n' || b[n-1] == '\r')) b[--n] = 0;
  wrenSetSlotString(vm, 0, b);
}
static void sys_isTTY(WrenVM *vm) { wrenSetSlotBool(vm, 0, isatty(0) && isatty(1)); }

static WrenForeignMethodFn bindForeign(WrenVM *vm, const char *module, const char *cls,
                                       bool isStatic, const char *sig) {
  (void)vm;
  if (strcmp(module, "hkos") || strcmp(cls, "Sys") || !isStatic) return NULL;
  if (!strcmp(sig, "runRaw(_)")) return sys_runRaw;
  if (!strcmp(sig, "captureRaw(_)")) return sys_captureRaw;
  if (!strcmp(sig, "getenv(_)")) return sys_getenv;
  if (!strcmp(sig, "exit(_)")) return sys_exit;
  if (!strcmp(sig, "time()")) return sys_time;
  if (!strcmp(sig, "args()")) return sys_args;
  if (!strcmp(sig, "script()")) return sys_script;
  if (!strcmp(sig, "readFile(_)")) return sys_readFile;
  if (!strcmp(sig, "writeFile(_,_)")) return sys_writeFile;
  if (!strcmp(sig, "appendFile(_,_)")) return sys_appendFile;
  if (!strcmp(sig, "exists(_)")) return sys_exists;
  if (!strcmp(sig, "isDir(_)")) return sys_isDir;
  if (!strcmp(sig, "chdir(_)")) return sys_chdir;
  if (!strcmp(sig, "cwd()")) return sys_cwd;
  if (!strcmp(sig, "readLine()")) return sys_readLine;
  if (!strcmp(sig, "isTTY()")) return sys_isTTY;
  return NULL;
}

static void writeFn(WrenVM *vm, const char *text) { (void)vm; fputs(text, stdout); fflush(stdout); }

static void errorFn(WrenVM *vm, WrenErrorType t, const char *module, int line, const char *msg) {
  (void)vm;
  fflush(stdout);
  if (t == WREN_ERROR_COMPILE) fprintf(stderr, "[%s line %d] %s\n", module, line, msg);
  else if (t == WREN_ERROR_RUNTIME) fprintf(stderr, "Runtime error: %s\n", msg);
  else if (t == WREN_ERROR_STACK_TRACE) fprintf(stderr, "  at %s:%d (%s)\n", module, line, msg);
}

/* Normalizacja sciezki modulu: usuwa "./" i rozwiazuje "x/../" */
static char *normalize(const char *in) {
  size_t L = strlen(in);
  char *out = malloc(L + 2);
  size_t o = 0; int abs = in[0] == '/';
  const char *p = in;
  char **segs = malloc(sizeof(char*) * (L + 1)); int ns = 0;
  char *copy = strdup(in);
  for (char *tok = strtok(copy, "/"); tok; tok = strtok(NULL, "/")) {
    if (!strcmp(tok, ".") || !*tok) continue;
    if (!strcmp(tok, "..") && ns > 0 && strcmp(segs[ns-1], "..")) { ns--; continue; }
    segs[ns++] = tok;
  }
  (void)p;
  if (abs) out[o++] = '/';
  for (int i = 0; i < ns; i++) {
    size_t sl = strlen(segs[i]);
    if (i) out[o++] = '/';
    memcpy(out + o, segs[i], sl); o += sl;
  }
  out[o] = 0;
  free(segs); free(copy);
  return out;
}

static char *resolveFn(WrenVM *vm, const char *importer, const char *name) {
  (void)vm;
  if (name[0] != '.') return strdup(name);          /* np. "hkos" */
  const char *slash = strrchr(importer, '/');
  size_t dl = slash ? (size_t)(slash - importer) + 1 : 0;
  char *joined = malloc(dl + strlen(name) + 1);
  memcpy(joined, importer, dl); strcpy(joined + dl, name);
  char *n = normalize(joined);
  free(joined);
  return n;
}

static void loadComplete(WrenVM *vm, const char *name, WrenLoadModuleResult r) {
  (void)vm; (void)name; if (r.source && r.userData) free((void*)r.source);
}

static WrenLoadModuleResult loadFn(WrenVM *vm, const char *name) {
  (void)vm;
  WrenLoadModuleResult r = {0};
  if (!strcmp(name, "hkos")) { r.source = HKOS_SRC; return r; }
  char *path = malloc(strlen(name) + 6);
  sprintf(path, "%s.wren", name);
  char *src = read_all(path, NULL);
  free(path);
  if (src) { r.source = src; r.onComplete = loadComplete; r.userData = src; }
  return r;
}

int main(int argc, char **argv) {
  if (argc < 2) { fprintf(stderr, "Uzycie: hkwren skrypt.wren [argumenty...]\n"); return 64; }
  g_argc = argc - 2; g_argv = argv + 2; g_script = argv[1];
  size_t len;
  char *src = read_all(argv[1], &len);
  if (!src) { fprintf(stderr, "hkwren: nie mozna otworzyc '%s'\n", argv[1]); return 66; }
  char *modname = strdup(argv[1]);
  size_t ml = strlen(modname);
  if (ml > 5 && !strcmp(modname + ml - 5, ".wren")) modname[ml - 5] = 0;
  char *nm = normalize(modname);

  WrenConfiguration cfg;
  wrenInitConfiguration(&cfg);
  cfg.writeFn = writeFn;
  cfg.errorFn = errorFn;
  cfg.resolveModuleFn = resolveFn;
  cfg.loadModuleFn = loadFn;
  cfg.bindForeignMethodFn = bindForeign;
  WrenVM *vm = wrenNewVM(&cfg);
  WrenInterpretResult res = wrenInterpret(vm, nm, src);
  wrenFreeVM(vm);
  free(src); free(modname); free(nm);
  fflush(stdout);
  return res == WREN_RESULT_COMPILE_ERROR ? 65 : res == WREN_RESULT_RUNTIME_ERROR ? 70 : 0;
}
