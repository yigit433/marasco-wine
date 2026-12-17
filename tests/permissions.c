/* Checks that write access for the Users group is still there when it is read back. */
#include <stdio.h>
#include <windows.h>
#include <aclapi.h>

static BYTE users[SECURITY_MAX_SID_SIZE];

/* Can Users write to the folder and to everything that is created in it? */
static int users_can_write(const char *path) {
    ACL *acl = NULL;
    void *descriptor = NULL, *entry;
    int found = 0;
    if (GetNamedSecurityInfoA(path, SE_FILE_OBJECT, DACL_SECURITY_INFORMATION, NULL, NULL, &acl, NULL, &descriptor) || !acl) return -1;
    for (DWORD i = 0; GetAce(acl, i, &entry); i++) {
        ACCESS_ALLOWED_ACE *ace = entry;
        if (ace->Header.AceType == ACCESS_ALLOWED_ACE_TYPE && EqualSid(&ace->SidStart, users) &&
            (ace->Mask & FILE_GENERIC_WRITE) == FILE_GENERIC_WRITE && (ace->Header.AceFlags & 3) == 3) found = 1;
    }
    LocalFree(descriptor);
    return found;
}

int main(void) {
    EXPLICIT_ACCESSA access = { FILE_ALL_ACCESS, SET_ACCESS, SUB_CONTAINERS_AND_OBJECTS_INHERIT };
    DWORD size = sizeof(users);
    ACL *acl = NULL;
    char path[] = "permissions";
    int before, after;

    CreateWellKnownSid(WinBuiltinUsersSid, NULL, users, &size);
    CreateDirectoryA(path, NULL);
    before = users_can_write(path);
    access.Trustee.TrusteeForm = TRUSTEE_IS_SID;
    access.Trustee.ptstrName = (char *)users;
    if (SetEntriesInAclA(1, &access, NULL, &acl) ||
        SetNamedSecurityInfoA(path, SE_FILE_OBJECT, DACL_SECURITY_INFORMATION, NULL, NULL, acl, NULL)) return printf("cannot set permissions\n"), 1;
    after = users_can_write(path);
    LocalFree(acl);
    RemoveDirectoryA(path);
    if (before || after != 1) return printf("failed: Users can write: before %d, after %d\n", before, after), 1;
    printf("permissions ok\n");
    return 0;
}
