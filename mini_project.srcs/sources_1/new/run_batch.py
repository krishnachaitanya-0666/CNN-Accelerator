"""
run_batch.py -- runs a range of images end to end, with a time limit on every program.

Run it from a NORMAL Command Prompt, in the project folder:

    python run_batch.py 35 56        (images img35.jpg ... img56.jpg)

For every image, at the image's OWN size (no rounding, no mapping):
  1. implements that size if impl_<H>x<W>.dcp does not exist yet
  2. converts the picture to hex, elaborates the simulation if needed, runs xsim
  3. makes power<N>.rpt  (vectorless power of that size, calculated once per size)

Needs in the folder: cnn_accelerator_top.v, cnn_accelerator_tb_image.v, constraints.xdc,
implement_per_size.tcl, power_size.tcl, the weights/bias hex files, and the img*.jpg files.
A log is written to batch_<first>_<last>_log.txt
"""
import os
import shutil
import subprocess
import sys
import time

from PIL import Image

os.chdir(os.path.dirname(os.path.abspath(__file__)))

VIVADO_BIN = r"C:\Xilinx\Vivado\2018.2\bin"
if os.path.isdir(VIVADO_BIN):
    os.environ["PATH"] = VIVADO_BIN + os.pathsep + os.environ["PATH"]

MIN_SIZE, MAX_SIZE = 16, 43          # sizes the design works for
XSIM_TIMEOUT = int(os.environ.get("XSIM_TIMEOUT", 180))   # seconds per xsim try
XSIM_TRIES = 2
XELAB_TIMEOUT = 900
XVLOG_TIMEOUT = 300
IMPL_TIMEOUT = 7200                  # implementation of one size
POWER_TIMEOUT = 900

LOG = None


def say(msg):
    print(msg, flush=True)
    if LOG:
        LOG.write(msg + "\n")
        LOG.flush()


def kill_tree(p):
    if os.name == "nt":
        subprocess.run(["taskkill", "/F", "/T", "/PID", str(p.pid)],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for name in ("xsim.exe", "xsimk.exe"):
            subprocess.run(["taskkill", "/F", "/IM", name],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    else:
        p.kill()


def find_tool(name):
    """On Windows Vivado's bin folder holds both 'xsim' (a Linux script that Windows cannot run)
    and 'xsim.bat'. Always pick the .bat / .cmd / .exe file."""
    if os.name == "nt":
        for ext in (".bat", ".cmd", ".exe"):
            p = shutil.which(name + ext)
            if p:
                return p
        return None
    return shutil.which(name)


LAST_RC = None
LAST_CMD = ""


def quote_arg(a):
    # A .bat file splits its arguments at '=', ',' and ';' unless they are in quotes.
    if any(c in a for c in ' \t=,;'):
        return '"' + a + '"'
    return a


def tail(path, n=12):
    try:
        return open(path, errors="replace").read().splitlines()[-n:]
    except OSError:
        return []


def run(cmd, timeout, logfile=None):
    """Runs a program with no console input and a time limit. Returns 'ok', 'timeout' or 'missing'."""
    global LAST_RC, LAST_CMD
    LAST_RC = None
    exe = find_tool(cmd[0])
    if exe is None:
        LAST_CMD = cmd[0]
        return "missing"
    if os.name == "nt":
        popen_arg = " ".join(quote_arg(x) for x in [exe] + cmd[1:])
        LAST_CMD = popen_arg
    else:
        popen_arg = [exe] + cmd[1:]
        LAST_CMD = " ".join(popen_arg)
    out = open(logfile, "w") if logfile else subprocess.DEVNULL
    try:
        p = subprocess.Popen(popen_arg, stdin=subprocess.DEVNULL,
                             stdout=out, stderr=subprocess.STDOUT)
        try:
            LAST_RC = p.wait(timeout=timeout)
            return "ok"
        except subprocess.TimeoutExpired:
            kill_tree(p)
            return "timeout"
    finally:
        if logfile:
            out.close()


def write_hex(jpg, out_path, h, w):
    try:
        import cv2
        img = cv2.imread(jpg, cv2.IMREAD_GRAYSCALE)
        if img is None:
            raise IOError(f"cannot read {jpg}")
        if img.shape != (h, w):
            img = cv2.resize(img, (w, h), interpolation=cv2.INTER_AREA)
    except ImportError:
        import numpy as np
        img = np.array(Image.open(jpg).convert("L"))
    with open(out_path, "w") as f:
        f.write("\n".join("%02x" % int(v) for v in img.flatten()) + "\n")


def snapshot_ok(tag):
    folder = os.path.join("xsim.dir", f"sim_{tag}")
    return os.path.isdir(folder) and any(n.startswith("xsimk") for n in os.listdir(folder))


def main():
    global LOG
    first, last = int(sys.argv[1]), int(sys.argv[2])
    name = f"{first}_{last}"
    LOG = open(f"batch_{name}_log.txt", "w")
    t0 = time.time()
    say(f"===== Batch {name} =====")

    for tool in ("xvlog", "xelab", "xsim", "vivado"):
        path = find_tool(tool)
        say(f"  {tool:7s}: {path}")
        if path is None:
            say(f"STOP: {tool} not found. Check that {VIVADO_BIN} exists, or add Vivado's bin folder to PATH.")
            LOG.close()
            return

    if os.name == "nt":
        for n in ("xsim.exe", "xsimk.exe"):
            subprocess.run(["taskkill", "/F", "/IM", n],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    # ---- real size of every picture ----
    sizes, failed, ok = {}, [], []
    for n in range(first, last + 1):
        path = f"img{n}.jpg"
        if not os.path.exists(path):
            say(f"FAILED img{n} : {path} not found")
            failed.append(n)
            continue
        w, h = Image.open(path).size
        if not (MIN_SIZE <= h <= MAX_SIZE and MIN_SIZE <= w <= MAX_SIZE):
            say(f"FAILED img{n} : size {h}x{w} is outside the {MIN_SIZE}-{MAX_SIZE} range the design works for")
            failed.append(n)
            continue
        sizes[n] = (h, w)

    # ---- phase 0: implement the sizes that have no implementation ----
    pairs = sorted(set(sizes.values()))
    missing = [p for p in pairs if not os.path.exists(f"impl_{p[0]}x{p[1]}.dcp")]
    say(f"sizes in this batch: {len(pairs)}   still to implement: {len(missing)}")
    bad = set()
    for h, w in missing:
        say(f"implementing {h}x{w} ... (takes several minutes)")
        run(["vivado", "-mode", "batch", "-source", "implement_per_size.tcl",
             "-tclargs", str(h), str(w)], IMPL_TIMEOUT, f"implement_{h}x{w}.log")
        if os.path.exists(f"impl_{h}x{w}.dcp"):
            say(f"implemented {h}x{w}")
        else:
            say(f"FAILED implementation of {h}x{w} (see implement_{h}x{w}.log)")
            for line in tail(f"implement_{h}x{w}.log", 8):
                say(f"    | {line}")
            bad.add((h, w))

    say("running xvlog ...")
    r = run(["xvlog", "cnn_accelerator_top.v", "cnn_accelerator_tb_image.v"], XVLOG_TIMEOUT, "xvlog.log")
    say(f"xvlog finished ({r})")

    # ---- phase 1: hex + simulation ----
    simmed = []
    for n in range(first, last + 1):
        if n not in sizes:
            continue
        h, w = sizes[n]
        tag = f"{h}x{w}"
        say(f"--- img{n} : {tag} ---")
        if (h, w) in bad:
            say(f"FAILED img{n} : no implementation for {tag}")
            failed.append(n)
            continue

        if not snapshot_ok(tag):
            say(f"  elaborating sim_{tag} ...")
            shutil.rmtree(os.path.join("xsim.dir", f"sim_{tag}"), ignore_errors=True)
            run(["xelab", "cnn_accelerator_tb_image", "-s", f"sim_{tag}",
                 "-generic_top", f"IMG_H={h}", "-generic_top", f"IMG_W={w}",
                 "-L", "unisims_ver", "-L", "simprims_ver", "-L", "unimacro_ver",
                 "--debug", "typical"], XELAB_TIMEOUT, f"xelab_{tag}.log")
            if not snapshot_ok(tag):
                say(f"FAILED img{n} : elaboration of sim_{tag} failed (see xelab_{tag}.log)")
                say(f"  command: {LAST_CMD}")
                for line in tail(f"xelab_{tag}.log"):
                    say(f"    | {line}")
                failed.append(n)
                continue

        for f in (f"ifmap_img{n}.hex", f"output_img{n}.hex", f"results_img{n}.txt"):
            if os.path.exists(f):
                os.remove(f)
        say("  converting image to hex ...")
        try:
            write_hex(f"img{n}.jpg", f"ifmap_img{n}.hex", h, w)
        except Exception as e:
            say(f"FAILED img{n} : image to hex failed : {e}")
            failed.append(n)
            continue

        finished = False
        for attempt in range(1, XSIM_TRIES + 1):
            say(f"  running xsim (try {attempt} of {XSIM_TRIES}, up to {XSIM_TIMEOUT} s) ...")
            for f in (f"output_img{n}.hex", f"results_img{n}.txt"):
                if os.path.exists(f):
                    os.remove(f)
            ts = time.time()
            status = run(["xsim", f"sim_{tag}", "-R",
                          "-testplusarg", f"IFMAP_FILE=ifmap_img{n}.hex",
                          "-testplusarg", f"OUTPUT_FILE=output_img{n}.hex",
                          "-testplusarg", f"RESULTS_FILE=results_img{n}.txt"],
                         XSIM_TIMEOUT, f"xsim_img{n}.log")
            if (os.path.exists(f"output_img{n}.hex") and os.path.exists(f"results_img{n}.txt")):
                say(f"  xsim finished in {time.time() - ts:.0f} s")
                finished = True
                break
            say(f"  xsim try {attempt} gave no result ({status}, exit code {LAST_RC})")
            say(f"  command: {LAST_CMD}")
            for line in tail(f"xsim_img{n}.log"):
                say(f"    | {line}")
        if not finished:
            say(f"FAILED img{n} : xsim did not finish for size {tag} (see xsim_img{n}.log)")
            failed.append(n)
            continue

        lines = sum(1 for _ in open(f"output_img{n}.hex") if _.strip())
        expected = (h // 2) * (w // 2)
        if lines != expected:
            say(f"  WARNING: output has {lines} values, expected {expected}")
        say(f"img{n} simulated OK")
        simmed.append(n)
        with open("sizes_used.csv", "a") as f:
            f.write(f"{n},{h},{w}\n")

    # ---- phase 2: power (vectorless: one report per size, copied to each image of that size) ----
    say("===== power reports =====")
    for h, w in sorted({sizes[n] for n in simmed}):
        rpt = f"power_size_{h}x{w}.rpt"
        if not os.path.exists(rpt):
            say(f"computing power for {h}x{w} ...")
            run(["vivado", "-mode", "batch", "-source", "power_size.tcl",
                 "-tclargs", str(h), str(w)], POWER_TIMEOUT, f"power_{h}x{w}.log")
        if not os.path.exists(rpt):
            say(f"FAILED power for {h}x{w} (see power_{h}x{w}.log)")
            continue
        for n in simmed:
            if sizes[n] == (h, w):
                shutil.copyfile(rpt, f"power{n}.rpt")
                ok.append(n)

    failed += [n for n in simmed if n not in ok]
    say(f"===== Batch {name} finished in {(time.time() - t0) / 60:.1f} min =====")
    say(f"OK     : {len(ok)} images")
    say(f"FAILED : {len(failed)} images  {sorted(set(failed))}")
    LOG.close()


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: python run_batch.py FIRST LAST     e.g.  python run_batch.py 35 56")
    main()
