"""Run only on the ephemeral macOS CI runner or an explicitly selected test device."""
import json, os, re, shlex, subprocess, time
from pathlib import Path

def sim(*args, timeout=110):
    argv = ["xcrun", "simctl", *args]
    print(shlex.join(argv), flush=True)
    result = subprocess.run(argv, capture_output=True, text=True, timeout=timeout)
    if result.stderr:
        print(result.stderr[-1200:])
    result.check_returncode()
    return result.stdout

def run(device):
    name = device["name"]
    udid = device["udid"]
    print("Testing on", name, udid)
    app = "output/sim/Build/Products/Debug-iphonesimulator/Wallet.app"
    bundle = "com.42not31.budgetify.ios27"
    def shot(screen, *args):
        result = sim("launch", "--terminate-running-process", udid, bundle, *args)
        print(result)
        pid = int(re.search(r": (\d+)", result).group(1))
        time.sleep(15 if screen in ("Large","Breakdown") else 10)
        os.kill(pid, 0)
        filename = Path("output/preview") / (screen + ".png")
        # A first capture can stall while SpringBoard catches up on the runner.
        for attempt in range(2):
            try:
                sim("io", udid, "screenshot", str(filename), timeout=90)
                if filename.stat().st_size >= 100000:
                    return
            except subprocess.TimeoutExpired:
                if attempt:
                    raise
                print("Retrying screenshot for", screen, flush=True)
            time.sleep(12)
            os.kill(pid,0)
        raise RuntimeError(f"Screen capture did not finish for {screen}")
    print(sim("bootstatus", udid, "-b", timeout=300)[-600:])
    time.sleep(10)
    try:
        sim("install", udid, app, timeout=150)
    except subprocess.TimeoutExpired:
        if os.environ.get("GITHUB_ACTIONS") != "true":
            raise
        print("First simulator install timed out. Retrying on the same disposable runner.")
        sim("shutdown", udid, timeout=100)
        sim("bootstatus", udid, "-b", timeout=200)
        time.sleep(10)
        sim("install", udid, app, timeout=150)
    print(sim("get_app_container", udid, bundle))
    shot("Fresh")
    shot("Light", "-previewData","-light")
    sim("ui", udid, "content_size", "accessibility-extra-large")
    shot("Large", "-previewData")
    sim("ui", udid, "content_size", "large")
    if os.environ.get("GITHUB_ACTIONS") == "true":
        # This is a disposable iOS simulator running only the in-memory sample.
        import signal
        documents = Path(sim("get_app_container", udid, bundle, "data").strip()) / "Documents"
        done, entry = documents / "tour-complete.txt", documents / "tour-entry.txt"
        documents.mkdir(exist_ok=True)
        for marker in (done, entry):
            marker.unlink(missing_ok=True)
        video = subprocess.Popen(["xcrun", "simctl", "io", udid, "recordVideo", "--codec=h264", "output/preview/Walkthrough.mp4"])
        try:
            time.sleep(1)
            sim("launch", "--terminate-running-process", udid, bundle, "-previewData", "-tour")
            for i in range(100):
                time.sleep(1)
                if done.exists():
                    break
        finally:
            if video.poll() is None:
                video.send_signal(signal.SIGINT)
                try:
                    video.wait(timeout=40)
                except subprocess.TimeoutExpired:
                    video.terminate()
        assert done.exists() and entry.exists(), "The wallet flow did not finish."
        print("Motion walkthrough passed", entry.read_text(), flush=True)
    shot("Wallet", "-previewData")
    shot("Breakdown", "-previewData", "-review")
    shot("Activity", "-previewData", "-activity")
    shot("Expense", "-previewData", "-expense")
    sim("ui", udid, "appearance", "dark")
    shot("Account","-previewData","-account")
    shot("Plans", "-previewData", "-plans")

devices = json.loads(sim("list", "devices", "available", "-j"))["devices"]
if os.environ.get("GITHUB_ACTIONS") == "true":
    candidates = [item for runtime, fleet in devices.items() if runtime.endswith("iOS-27-0")
                  for item in fleet if item["name"].startswith("iPhone")]
    preferred = ["iPhone 13", "iPhone 17e", "iPhone 17", "iPhone 17 Pro"]
    candidates.sort(key=lambda x: preferred.index(x["name"]) if x["name"] in preferred else 10)
    device = candidates[0]
else:
    device = next(x for fleet in devices.values() for x in fleet if x["udid"] == os.environ["TEST_SIMULATOR_UDID"])
run(device)
