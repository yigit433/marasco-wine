/* Checks that Windows programs are told about changes in a folder. */
#include <stdio.h>
#include <string.h>
#include <windows.h>

static int failed;

static void check(int ok, const char *what) {
    if (ok) return;
    printf("failed: %s\n", what);
    failed = 1;
}

static void put(const char *path, const char *text) {
    DWORD size;
    HANDLE file = CreateFileA(path, GENERIC_WRITE, 7, NULL, OPEN_ALWAYS, 0, NULL);
    SetFilePointer(file, 0, NULL, FILE_END);
    WriteFile(file, text, strlen(text), &size, NULL);
    CloseHandle(file);
}

struct watch { HANDLE folder; OVERLAPPED overlapped; BOOL subtree; DWORD buffer[16384]; };

static void request(struct watch *watch) {
    ResetEvent(watch->overlapped.hEvent);
    if (!ReadDirectoryChangesW(watch->folder, watch->buffer, sizeof(watch->buffer), watch->subtree,
            FILE_NOTIFY_CHANGE_FILE_NAME | FILE_NOTIFY_CHANGE_DIR_NAME | FILE_NOTIFY_CHANGE_LAST_WRITE, NULL, &watch->overlapped, NULL))
        check(0, "ReadDirectoryChangesW");
}

static void start(struct watch *watch, const char *path, BOOL subtree) {
    memset(watch, 0, sizeof(*watch));
    watch->folder = CreateFileA(path, FILE_LIST_DIRECTORY, 7, NULL, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OVERLAPPED, NULL);
    watch->overlapped.hEvent = CreateEventA(NULL, TRUE, FALSE, NULL);
    watch->subtree = subtree;
    request(watch);
}

static void stop(struct watch *watch) {
    DWORD size;
    CancelIo(watch->folder);
    GetOverlappedResult(watch->folder, &watch->overlapped, &size, TRUE);
    CloseHandle(watch->folder);
    CloseHandle(watch->overlapped.hEvent);
}

/* Collects "+name ~name <old >new -name " until nothing happens for a second. */
static const char *changes(struct watch *watch) {
    static char text[65536];
    static const char marks[] = "?+-~<>";
    DWORD size, wait = 5000;
    text[0] = 0;
    while (WaitForSingleObject(watch->overlapped.hEvent, wait) == WAIT_OBJECT_0) {
        wait = 1000;
        if (GetOverlappedResult(watch->folder, &watch->overlapped, &size, FALSE) && size) {
            FILE_NOTIFY_INFORMATION *info = (void *)watch->buffer;
            for (;;) {
                char name[MAX_PATH] = "";
                WideCharToMultiByte(CP_UTF8, 0, info->FileName, info->FileNameLength / 2, name, sizeof(name) - 1, NULL, NULL);
                if (strlen(text) + strlen(name) + 3 < sizeof(text))
                    sprintf(text + strlen(text), "%c%s ", marks[info->Action], name);
                if (!info->NextEntryOffset) break;
                info = (void *)((char *)info + info->NextEntryOffset);
            }
        } else strcat(text, "lost ");
        request(watch);
    }
    return text;
}

static void expect(struct watch *watch, const char *what, const char *wanted) {
    const char *got = changes(watch);
    if (strcmp(got, wanted)) printf("%s: expected \"%s\", got \"%s\"\n", what, wanted, got);
    check(!strcmp(got, wanted), what);
}

int main(void) {
    static struct watch tree, flat;
    char name[MAX_PATH];
    const char *got;
    HANDLE notification;
    int i, count = 0;

    CreateDirectoryA("changes", NULL);
    put("changes\\old.txt", "1");
    start(&tree, "changes", TRUE);
    start(&flat, "changes", FALSE);

    put("changes\\old.txt", "2"); expect(&tree, "write", "~old.txt "); expect(&flat, "write, one folder", "~old.txt ");
    put("changes\\old.txt", "3"); expect(&tree, "second write", "~old.txt ");
    put("changes\\new.txt", "1"); expect(&tree, "create", "+new.txt ~new.txt ");
    put("changes\\new.txt", "2"); expect(&tree, "write to a new file", "~new.txt ");
    MoveFileA("changes\\new.txt", "changes\\moved.txt"); got = changes(&tree);
    check(!strncmp(got, "<new.txt >moved.txt ", 20), "rename"); if (failed) printf("rename: \"%s\"\n", got);
    DeleteFileA("changes\\moved.txt"); expect(&tree, "delete", "-moved.txt ");
    CreateDirectoryA("changes\\sub", NULL); expect(&tree, "create folder", "+sub ");
    changes(&flat);
    put("changes\\sub\\\xfe.txt", "1"); got = changes(&tree);
    check(!strncmp(got, "+sub\\", 5), "create in subfolder");
    check(WaitForSingleObject(flat.overlapped.hEvent, 0) == WAIT_TIMEOUT, "subfolder is not reported without subtree");
    DeleteFileA("changes\\sub\\\xfe.txt"); changes(&tree);

    for (i = 0; i < 500; i++) { sprintf(name, "changes\\sub\\%d", i); put(name, "1"); }
    for (got = changes(&tree); *got; got++) count += *got == '+';
    check(count == 500, "500 files"); if (count != 500) printf("%d of 500 files\n", count);
    for (i = 0; i < 500; i++) { sprintf(name, "changes\\sub\\%d", i); DeleteFileA(name); }
    changes(&tree);
    stop(&tree); stop(&flat);

    notification = FindFirstChangeNotificationA("changes", FALSE, FILE_NOTIFY_CHANGE_LAST_WRITE);
    check(WaitForSingleObject(notification, 1000) == WAIT_TIMEOUT, "FindFirstChangeNotification without a change");
    FindNextChangeNotification(notification);
    put("changes\\old.txt", "4");
    check(WaitForSingleObject(notification, 5000) == WAIT_OBJECT_0, "FindFirstChangeNotification");
    FindCloseChangeNotification(notification);

    DeleteFileA("changes\\old.txt"); RemoveDirectoryA("changes\\sub"); RemoveDirectoryA("changes");
    if (!failed) printf("changes ok\n");
    return failed;
}
