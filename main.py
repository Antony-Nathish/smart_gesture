"""Launch SmartGesture after validating its dependencies and startup resources."""

import ctypes
import importlib.util
import os
import queue
import subprocess
import sys
import threading
import time
import traceback
import tkinter as tk
from pathlib import Path
from tkinter import ttk


APP_DIR = Path(__file__).resolve().parent
LOG_FILE = APP_DIR / "startup-error.log"
INSTALL_LOG = APP_DIR / "setup-install.log"
LOGO_FILE = APP_DIR / "Controls" / "SmartGesture Logo.png"
STATUS_FILE = os.environ.get("SMARTGESTURE_STARTUP_STATUS_FILE")
HOSTED_LOADING_SCREEN = os.environ.get("SMARTGESTURE_LOADING_HOST") == "1"
SUPPORTED_PYTHON = (3, 9) <= sys.version_info[:2] < (3, 13)

REQUIRED_MODULES = {
    "cv2": "opencv-python",
    "mediapipe": "mediapipe",
    "pyautogui": "pyautogui",
    "numpy": "numpy",
    "PIL": "Pillow",
}


def _write_status(value):
    """Publish startup progress for the PowerShell loading window, if present."""
    if not STATUS_FILE:
        return
    status_path = Path(STATUS_FILE)
    temporary_path = status_path.with_suffix(status_path.suffix + ".tmp")
    try:
        temporary_path.write_text(value, encoding="utf-8")
        temporary_path.replace(status_path)
    except OSError:
        _log_error("Could not update the startup status file.")


def _log_error(details):
    try:
        with LOG_FILE.open("a", encoding="utf-8") as log:
            log.write(f"\n{'=' * 72}\n{time.strftime('%Y-%m-%d %H:%M:%S')}\n")
            log.write(details.rstrip() + "\n")
    except OSError as exc:
        return f"Could not write startup-error.log: {exc}"
    return None


def _missing_packages():
    missing = []
    for module_name, package_name in REQUIRED_MODULES.items():
        try:
            available = importlib.util.find_spec(module_name) is not None
        except (ImportError, ValueError):
            available = False
        if not available:
            missing.append(package_name)
    return missing


class StartupScreen:
    """Tk loading screen used when main.py is launched outside the setup UI."""

    BG = "#070b17"
    TEXT = "#f4f7ff"
    MUTED = "#91a4c4"
    CYAN = "#42e8f5"

    def __init__(self):
        self.root = tk.Tk()
        self.root.title("SmartGesture")
        self.root.configure(bg=self.BG)
        self.root.resizable(False, False)
        self.root.geometry("560x650")
        self._center_window()

        self.events = queue.Queue()
        self.cancel_event = threading.Event()
        self.process_lock = threading.Lock()
        self.process = None
        self.worker = None
        self.mutex = None
        self.closing = False
        self.dashboard_class = None
        self.dashboard = None
        self._progress_offset = 0
        self._dot_count = 0
        self._status_fade_id = None

        self._build_ui()
        self.root.protocol("WM_DELETE_WINDOW", self.close)
        self.root.after(80, self._poll_events)
        self.root.after(40, self._animate)
        self._start_worker()

    def _center_window(self):
        self.root.update_idletasks()
        x = (self.root.winfo_screenwidth() - 560) // 2
        y = (self.root.winfo_screenheight() - 650) // 2
        self.root.geometry(f"560x650+{x}+{y}")

    def _build_ui(self):
        canvas = tk.Canvas(
            self.root, width=560, height=650, bg=self.BG,
            highlightthickness=0,
        )
        canvas.pack(fill="both", expand=True)
        canvas.create_oval(125, 55, 435, 365, outline="#111d38", width=2)
        canvas.create_oval(150, 80, 410, 340, outline="#101a31", width=1)

        self.logo_image = None
        try:
            logo = tk.PhotoImage(file=str(LOGO_FILE))
            scale = max(1, (max(logo.width(), logo.height()) + 219) // 220)
            if scale > 1:
                logo = logo.subsample(scale, scale)
            self.logo_image = logo
            canvas.create_image(280, 190, image=self.logo_image)
        except (tk.TclError, OSError):
            self.events.put((
                "error",
                "The SmartGesture logo could not be loaded. Check the Controls folder.",
                "Logo loading failed",
            ))

        canvas.create_text(
            280, 345, text="SmartGesture", fill=self.TEXT,
            font=("Segoe UI", 30, "bold"),
        )
        canvas.create_text(
            280, 383, text="HAND GESTURE CONTROL",
            fill=self.CYAN, font=("Segoe UI", 9, "bold"),
        )

        self.status = tk.Label(
            canvas, text="Initializing SmartGesture",
            bg=self.BG, fg=self.TEXT, font=("Segoe UI", 11),
        )
        canvas.create_window(280, 440, window=self.status)

        self.progress = tk.Canvas(
            self.root, width=380, height=6, bg="#17233b",
            highlightthickness=0, bd=0,
        )
        self.progress.pack()
        self.progress.place(x=90, y=470)
        self.progress_bar = self.progress.create_rectangle(
            0, 0, 100, 6, fill=self.CYAN, outline="",
        )

        self.error_text = tk.Label(
            self.root, text="", bg=self.BG, fg="#ff8895",
            font=("Segoe UI", 10), wraplength=420, justify="center",
        )
        self.retry_button = ttk.Button(
            self.root, text="Retry", command=self._start_worker,
        )
        self.exit_button = ttk.Button(
            self.root, text="Exit", command=self.close,
        )

        footer = tk.Label(
            canvas, text="SECURE  •  PRIVATE  •  HANDS-FREE",
            bg=self.BG, fg=self.MUTED, font=("Segoe UI", 8, "bold"),
        )
        canvas.create_window(280, 580, window=footer)

    def _set_status(self, message):
        if not self.closing:
            self.status.configure(text=message, fg="#61718d")
            self._dot_count = 0
            if self._status_fade_id is not None:
                self.root.after_cancel(self._status_fade_id)
            self._fade_status(0)

    def _fade_status(self, step):
        if self.closing:
            return
        ratio = min(1.0, step / 8)
        red = round(97 + (244 - 97) * ratio)
        green = round(113 + (247 - 113) * ratio)
        blue = round(141 + (255 - 141) * ratio)
        self.status.configure(fg=f"#{red:02x}{green:02x}{blue:02x}")
        if step < 8:
            self._status_fade_id = self.root.after(
                35, lambda: self._fade_status(step + 1),
            )
        else:
            self._status_fade_id = None

    def _animate(self):
        if self.closing:
            return
        width = 380
        segment_width = 92
        self._progress_offset = (self._progress_offset + 8) % (width + segment_width)
        left = self._progress_offset - segment_width
        right = min(width, self._progress_offset)
        left = max(0, left)
        if right <= left:
            left, right = 0, segment_width
        self.progress.coords(self.progress_bar, left, 0, right, 6)
        if self.worker and self.worker.is_alive():
            self._dot_count = (self._dot_count + 1) % 4
            text = self.status.cget("text").rstrip(".")
            self.status.configure(text=text + "." * self._dot_count)
        self.root.after(50, self._animate)

    def _poll_events(self):
        if self.closing:
            return
        try:
            while True:
                event = self.events.get_nowait()
                if event[0] == "status":
                    self._set_status(event[1])
                elif event[0] == "error":
                    self._show_error(event[1], event[2])
                elif event[0] == "ready":
                    self.dashboard_class = event[1]
                    self._release_mutex()
                    self.closing = True
                    for child in self.root.winfo_children():
                        child.destroy()
                    self.root.title("Gesture-Cursor | Dashboard")
                    self.root.geometry("1160x790")
                    self.root.minsize(760, 560)
                    self.root.resizable(True, True)
                    self.dashboard = self.dashboard_class(master=self.root)
                    return
        except queue.Empty:
            pass
        self.root.after(80, self._poll_events)

    def _show_error(self, message, component):
        self._set_status(f"{component} failed")
        self.progress.place_forget()
        self.error_text.configure(text=message)
        self.error_text.place(x=70, y=465, width=420)
        self.retry_button.place(x=190, y=530, width=80, height=34)
        self.exit_button.place(x=290, y=530, width=80, height=34)

    def _start_worker(self):
        if self.closing or (self.worker and self.worker.is_alive()):
            return
        self.cancel_event.clear()
        self.error_text.place_forget()
        self.retry_button.place_forget()
        self.exit_button.place_forget()
        self.progress.place(x=90, y=470)
        self._set_status("Checking required packages")
        if not self._acquire_mutex():
            self.events.put((
                "error",
                "Another SmartGesture startup is already checking packages. "
                "Close the other startup window and retry.",
                "Startup already in progress",
            ))
            return
        self.worker = threading.Thread(target=self._initialize, daemon=True)
        self.worker.start()

    def _acquire_mutex(self):
        if HOSTED_LOADING_SCREEN or os.name != "nt":
            return True
        if self.mutex:
            return True
        kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
        create_mutex = kernel32.CreateMutexW
        create_mutex.argtypes = (ctypes.c_void_p, ctypes.c_bool, ctypes.c_wchar_p)
        create_mutex.restype = ctypes.c_void_p
        ctypes.set_last_error(0)
        handle = create_mutex(None, True, "Local\\SmartGestureDependencyInstall")
        if not handle:
            return False
        if ctypes.get_last_error() == 183:
            close_handle = kernel32.CloseHandle
            close_handle.argtypes = (ctypes.c_void_p,)
            close_handle(handle)
            return False
        self.mutex = handle
        return True

    def _release_mutex(self):
        if not self.mutex:
            return
        kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
        release_mutex = kernel32.ReleaseMutex
        release_mutex.argtypes = (ctypes.c_void_p,)
        close_handle = kernel32.CloseHandle
        close_handle.argtypes = (ctypes.c_void_p,)
        release_mutex(self.mutex)
        close_handle(self.mutex)
        self.mutex = None

    def _publish_status(self, message):
        if HOSTED_LOADING_SCREEN:
            _write_status(f"STATUS|{message}")
        else:
            self.events.put(("status", message))

    def _initialize(self):
        tracker = None
        camera = None
        component = "Dependency verification"
        try:
            self._publish_status("Checking required packages")
            missing = _missing_packages()
            requirements = APP_DIR / "requirements.txt"
            if missing:
                if not requirements.is_file():
                    raise RuntimeError("requirements.txt was not found.")
                component = "Package installation"
                self._publish_status("Installing missing packages")
                with INSTALL_LOG.open("a", encoding="utf-8") as log:
                    log.write(
                        f"\nInstalling missing packages: {', '.join(missing)}\n"
                    )
                    process = subprocess.Popen(
                        [
                            sys.executable, "-m", "pip", "install", "-r",
                            str(requirements), "--prefer-binary", "--timeout",
                            "120", "--retries", "3",
                        ],
                        cwd=APP_DIR,
                        stdout=log,
                        stderr=subprocess.STDOUT,
                        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
                    )
                    with self.process_lock:
                        self.process = process
                    while process.poll() is None:
                        if self.cancel_event.wait(0.2):
                            try:
                                process.terminate()
                            except OSError:
                                pass
                            process.wait(timeout=5)
                            raise RuntimeError("Startup was cancelled.")
                    with self.process_lock:
                        self.process = None
                    if process.returncode:
                        raise RuntimeError(
                            "Could not install required package(s): "
                            f"{', '.join(missing)}. Check setup-install.log and retry."
                        )

            if self.cancel_event.is_set():
                return
            component = "Dependency verification"
            self._publish_status("Verifying dependencies")
            with INSTALL_LOG.open("a", encoding="utf-8") as log:
                check = subprocess.run(
                    [sys.executable, "-m", "pip", "check"],
                    cwd=APP_DIR,
                    stdout=log,
                    stderr=subprocess.STDOUT,
                    check=False,
                    creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
                )
            if check.returncode:
                raise RuntimeError(
                    "Python package conflicts were found. See setup-install.log."
                )

            component = "Application modules"
            self._publish_status("Loading application modules")
            from control_dashboard import GestureDashboard
            import config
            from gesture_controller import GestureController
            from hand_tracker import HandTracker
            from mouse_controller import MouseController

            if HOSTED_LOADING_SCREEN:
                component = "Application launch"
                self._publish_status("Launching application")
                dashboard = GestureDashboard(startup_callback=_write_status)
                dashboard.mainloop()
                return

            if self.cancel_event.is_set():
                return
            component = "Hand landmark model"
            self._publish_status("Initializing hand landmark model")
            tracker = HandTracker()
            tracker.close()
            tracker = None

            if self.cancel_event.is_set():
                return
            component = "Camera"
            self._publish_status("Initializing camera")
            import cv2

            camera = cv2.VideoCapture(config.CAMERA_INDEX)
            if not camera.isOpened():
                raise RuntimeError(
                    f"Cannot open webcam index {config.CAMERA_INDEX}. "
                    "Connect a camera, close other camera applications, "
                    "and check Windows camera permissions."
                )
            camera.set(cv2.CAP_PROP_FRAME_WIDTH, config.CAMERA_WIDTH)
            camera.set(cv2.CAP_PROP_FRAME_HEIGHT, config.CAMERA_HEIGHT)
            camera_ok = False
            for _ in range(10):
                if self.cancel_event.is_set():
                    return
                camera_ok, _ = camera.read()
                if camera_ok:
                    break
                time.sleep(0.1)
            if not camera_ok:
                raise RuntimeError(
                    "The webcam opened but did not provide a video frame. "
                    "Close other camera applications and retry."
                )
            camera.release()
            camera = None

            component = "Gesture detection"
            self._publish_status("Starting gesture detection")
            mouse = MouseController()
            GestureController(mouse, config.CAMERA_WIDTH, config.CAMERA_HEIGHT)

            if self.cancel_event.is_set():
                return
            component = "Application launch"
            self._publish_status("Launching application")
            self.events.put(("ready", GestureDashboard))
        except Exception as exc:
            details = traceback.format_exc()
            log_failure = _log_error(f"{component}: {exc}\n{details}")
            message = str(exc) or f"{component} could not be initialized."
            if log_failure:
                message = f"{message} {log_failure}"
            if HOSTED_LOADING_SCREEN:
                _write_status(f"ERROR|{component}|{message}")
            elif not self.cancel_event.is_set():
                self.events.put(("error", message, component))
        finally:
            if tracker is not None:
                try:
                    tracker.close()
                except Exception:
                    _log_error("Could not close the startup hand tracker.\n" + traceback.format_exc())
            if camera is not None:
                try:
                    camera.release()
                except Exception:
                    _log_error("Could not release the startup camera.\n" + traceback.format_exc())

    def close(self):
        if self.closing:
            return
        self.closing = True
        self.cancel_event.set()
        with self.process_lock:
            process = self.process
        if process and process.poll() is None:
            try:
                process.terminate()
            except OSError:
                pass
        self._release_mutex()
        self.root.destroy()

    def run(self):
        self.root.mainloop()


def _relaunch_supported_python():
    venv_python = APP_DIR / ".venv" / "Scripts" / "python.exe"
    if not venv_python.is_file():
        return False
    try:
        result = subprocess.run(
            [
                str(venv_python),
                "-c",
                "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')",
            ],
            capture_output=True,
            check=False,
            text=True,
        )
    except OSError:
        return False
    if result.returncode or result.stdout.strip() != "3.12":
        return False
    pythonw = venv_python.with_name("pythonw.exe")
    executable = pythonw if pythonw.is_file() else venv_python
    try:
        subprocess.Popen(
            [str(executable), str(Path(__file__).resolve())],
            cwd=APP_DIR,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
        )
    except OSError:
        return False
    return True


def main():
    if not SUPPORTED_PYTHON:
        if _relaunch_supported_python():
            return
        raise SystemExit(
            "SmartGesture requires Python 3.9-3.12. Run run.bat to create "
            "the compatible virtual environment and install dependencies."
        )
    if HOSTED_LOADING_SCREEN:
        HostedStartup()._initialize()
    else:
        StartupScreen().run()


class HostedStartup:
    """Runs initialization while setup.ps1 owns the visible loading window."""

    def __init__(self):
        self.cancel_event = threading.Event()
        self.process_lock = threading.Lock()
        self.process = None

    def _publish_status(self, message):
        _write_status(f"STATUS|{message}")

    _initialize = StartupScreen._initialize


if __name__ == "__main__":
    main()
