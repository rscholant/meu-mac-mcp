"""Local macOS Keychain storage for Meu Mac MCP OAuth credentials."""

import ctypes as c
from functools import lru_cache

SERVICE = b"dev.meumacmcp.oauth"
ACCOUNT = b"footbridge"
NOT_FOUND = -25300


@lru_cache
def security():
    library = c.CDLL("/System/Library/Frameworks/Security.framework/Security")
    pointer = c.c_void_p
    length = c.c_uint32
    library.SecKeychainFindGenericPassword.argtypes = [
        pointer, length, c.c_char_p, length, c.c_char_p,
        c.POINTER(length), c.POINTER(pointer), c.POINTER(pointer),
    ]
    library.SecKeychainAddGenericPassword.argtypes = [
        pointer, length, c.c_char_p, length, c.c_char_p, length, pointer, c.POINTER(pointer),
    ]
    library.SecKeychainItemModifyAttributesAndData.argtypes = [pointer, pointer, length, pointer]
    library.SecKeychainItemFreeContent.argtypes = [pointer, pointer]
    core = c.CDLL("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
    core.CFRelease.argtypes = [pointer]
    core.CFRelease.restype = None
    return library, core


def check(status):
    if status:
        raise RuntimeError(f"Keychain retornou o erro {status}.")


def read():
    library, _ = security()
    size, data = c.c_uint32(), c.c_void_p()
    status = library.SecKeychainFindGenericPassword(
        None, len(SERVICE), SERVICE, len(ACCOUNT), ACCOUNT, c.byref(size), c.byref(data), None
    )
    if status == NOT_FOUND:
        raise KeyError("OAuth ausente no Keychain.")
    check(status)
    try:
        return c.string_at(data, size.value)
    finally:
        library.SecKeychainItemFreeContent(None, data)


def write(value: bytes):
    library, core = security()
    item = c.c_void_p()
    status = library.SecKeychainFindGenericPassword(
        None, len(SERVICE), SERVICE, len(ACCOUNT), ACCOUNT, None, None, c.byref(item)
    )
    buffer = c.create_string_buffer(value)
    if status == NOT_FOUND:
        check(library.SecKeychainAddGenericPassword(
            None, len(SERVICE), SERVICE, len(ACCOUNT), ACCOUNT, len(value), buffer, None
        ))
    else:
        check(status)
        try:
            check(library.SecKeychainItemModifyAttributesAndData(item, None, len(value), buffer))
        finally:
            core.CFRelease(item)
