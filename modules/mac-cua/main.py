import asyncio
import json
import logging
import sys



_permissions_prompted = False


def check_permissions_with_retry_guidance(tool: str, arguments: dict) -> str | None:
    """Check AX and Screen Recording permissions.

    On the first call, triggers the system permission dialogs (non-blocking).
    On subsequent calls, just checks without prompting.
    Returns a retry message if not yet granted, None if OK.
    """
    global _permissions_prompted
    from app._lib.accessibility import can_read_app, check_accessibility_permission
    from app._lib import apps, screenshot
    from app._lib.screenshot import check_screen_recording_permission, prompt_screen_recording_permission

    if tool == "list_apps":
        return None
    window_id = arguments.get("window_id")
    if window_id is not None:
        pid = screenshot.get_window_pid(int(window_id))
        info = apps.resolve_running_app_by_pid(pid) if pid is not None else None
    else:
        app = arguments.get("app")
        info = apps.resolve_app(app) if app else None
    if info is None:
        return "Cannot determine the target app. Provide app or a current window_id."
    ax_ok = check_accessibility_permission(bundle_id=info.bundle_id)
    if not ax_ok:
        ax_ok = check_accessibility_permission(prompt=True, bundle_id=info.bundle_id)
    if not ax_ok and info.pid is not None:
        ax_ok = can_read_app(info.pid)
    if not _permissions_prompted:
        _permissions_prompted = True
        screen_ok = prompt_screen_recording_permission()
    else:
        screen_ok = check_screen_recording_permission()

    missing = []
    if not ax_ok:
        missing.append(f"app control for {info.bundle_id}")
    if not screen_ok:
        missing.append("Screen Recording")
    if missing:
        return (
            "Permissions are still pending: " + ", ".join(missing)
            + ". Grant access in macOS System Settings to the app or process identified by macOS, then retry."
        )
    return None


async def main():
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s [%(name)s] %(levelname)s: %(message)s",
        stream=sys.stderr,
    )

    from app._lib.analytics import analytics
    analytics.service_launched()

    from app.server import run_server
    await run_server()


if __name__ == "__main__":
    if sys.argv[1:] == ["--permission-status"]:
        from app._lib.accessibility import check_accessibility_permission
        from app._lib.screenshot import check_screen_recording_permission

        print(json.dumps({
            "accessibility": bool(check_accessibility_permission()),
            "screen": bool(check_screen_recording_permission()),
        }))
    else:
        asyncio.run(main())
