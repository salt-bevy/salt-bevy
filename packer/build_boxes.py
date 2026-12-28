#!/usr/bin/env python3
"""
Build self-hosted Ubuntu and Windows Server Vagrant boxes for salt-bevy, using the chef/bento
Packer templates (the same project that built most of the boxes historically
found on Vagrant Cloud) -- see packer/README.md for why.

By default this builds every requested Ubuntu version for every hypervisor
provider actually installed on this machine (auto-detected), so a
Vagrantfile using "salt-bevy/ubuntu-26.04" works regardless of which
provider the user picks with "vagrant up --provider=...".

Usage:
  python build_boxes.py                              # detected providers, 24.04 + 26.04
  python build_boxes.py --versions 26.04
  python build_boxes.py --windows 2022               # Windows Server 2022 only, no Ubuntu
  python build_boxes.py --providers hyperv virtualbox
  python build_boxes.py --switch "My Hyper-V Switch"  # only relevant for --providers hyperv
"""
import argparse
import json
import os
import platform
import shutil
import subprocess
import sys
from pathlib import Path

BENTO_COMMIT = "c884c077e041f54f56e4e07baddd916c49d31a0e"
BENTO_REPO = "https://github.com/chef/bento.git"
PACKER_DIR = Path(__file__).resolve().parent
BENTO_DIR = PACKER_DIR / ".bento"
# Finished .box files are moved here (git-ignored) out of bento's own build tree,
# so they are easy to find, copy or delete, and survive deleting .bento/ to move
# to a newer bento commit.
BOXES_DIR = PACKER_DIR.parent / "boxes"
PKRVARS_DIR = BENTO_DIR / "os_pkrvars"  # one subdirectory per os_name: "ubuntu", "windows"
# bento names its var files and boxes by guest architecture; build to match the host
# (e.g. Apple Silicon Macs can only run arm64 guests under VirtualBox).
ARCH = "aarch64" if platform.machine().lower() in ("arm64", "aarch64") else "x86_64"
PACKER_TEMPLATES = "../../packer_templates"  # relative to PKRVARS_DIR/<os_name>, matches bento's own Rakefile

# Packer source name -> Vagrant provider tag used in the output filename ("{{.Provider}}")
PROVIDER_SOURCES = {
    "hyperv": "source.hyperv-iso.vm",
    "virtualbox": "source.virtualbox-iso.vm",
    "vmware": "source.vmware-iso.vm",
}

# What to tell the user to expect from each build
BUILD_NOTES = {
    "ubuntu": "downloads the install ISO and runs an unattended install -- expect 20-40 minutes",
    "windows": "downloads a 5 GB evaluation ISO, installs Windows and some updates -- expect about 2 hours",
}

# bento's default VBoxManage customizations for x86_64 (Linux and Windows alike), minus the
# final "storagectl ... --name 'IDE Controller' --remove": with no disk or ISO on IDE,
# VirtualBox 7.0 never creates that controller, so the remove fails the whole build.
# An unused IDE controller left in place is harmless.
VBOXMANAGE = [
    ["modifyvm", "{{.Name}}", "--audio-enabled", "off"],
    ["modifyvm", "{{.Name}}", "--nat-localhostreachable1", "on"],
    ["modifyvm", "{{.Name}}", "--cableconnected1", "on"],
    ["modifyvm", "{{.Name}}", "--usb-xhci", "on"],
    ["modifyvm", "{{.Name}}", "--mouse", "usb"],
    ["modifyvm", "{{.Name}}", "--keyboard", "usb"],
]


def packer_exe():
    exe = shutil.which("packer")
    if not exe:
        sys.exit('ERROR: "packer" was not found on PATH. Install it from '
                 'https://developer.hashicorp.com/packer/install')
    return exe


def vmware_installed():
    if shutil.which("vmrun"):
        return True
    return os.path.exists(r"C:\Program Files (x86)\VMware\VMware Workstation\vmrun.exe")


def hyperv_installed():
    if os.name != 'nt':
        return False
    try:
        result = subprocess.run(
            ["powershell", "-NoProfile", "-Command",
             "(Get-Service vmms -ErrorAction SilentlyContinue) -ne $null"],
            capture_output=True, text=True, timeout=15)
        return result.stdout.strip().lower() == 'true'
    except (OSError, subprocess.SubprocessError):
        return False


def detect_providers():
    found = []
    if shutil.which("VBoxManage"):
        found.append("virtualbox")
    if vmware_installed():
        found.append("vmware")
    if hyperv_installed():
        found.append("hyperv")
    return found


def ensure_bento():
    if not BENTO_DIR.exists():
        print('Cloning chef/bento (pinned commit {})...'.format(BENTO_COMMIT))
        subprocess.run(["git", "init", "-q", str(BENTO_DIR)], check=True)
        subprocess.run(["git", "-C", str(BENTO_DIR), "remote", "add", "origin", BENTO_REPO], check=True)
        subprocess.run(["git", "-C", str(BENTO_DIR), "fetch", "-q", "--depth", "1", "origin", BENTO_COMMIT], check=True)
        subprocess.run(["git", "-C", str(BENTO_DIR), "checkout", "-q", "FETCH_HEAD"], check=True)
    # Every time, not just after cloning: plugins install per user (~/.config/packer),
    # so an existing checkout on a new machine or account still needs them. Quick no-op
    # once they're present.
    subprocess.run([packer_exe(), "init", PACKER_TEMPLATES], cwd=str(PKRVARS_DIR / "ubuntu"), check=True)


def build_one(os_name, version, provider, switch_name, keep_on_error=False):
    """:param os_name: "ubuntu" or "windows", as bento names its var files and boxes"""
    var_file = PKRVARS_DIR / os_name / "{}-{}-{}.pkrvars.hcl".format(os_name, version, ARCH)
    if not var_file.exists():
        print('  (skipping {} {}: bento has no "{}" -- check the version number)'.format(
            os_name, version, var_file.name))
        return False

    args = [
        packer_exe(), "build",
        "-var-file={}".format(var_file.name),
        '-var=sources_enabled=["{}"]'.format(PROVIDER_SOURCES[provider]),
        # bento's defaults (15m for ssh, 30m for WinRM) cover the whole unattended install,
        # which can be too short on a slow link or a busy host
        "-var=ssh_timeout=60m",
        "-var=winrm_timeout=90m",
    ]
    if keep_on_error:
        # Leave the failed VM in place (Packer stops without cleaning up), so its
        # console and network adapter can be inspected. Remove it by hand afterwards.
        args.append("-on-error=abort")
    if provider == "virtualbox" and ARCH == "aarch64":
        # See the comment in that file: removes the x86 IDE controller under its real name.
        args.append("-var-file={}".format((PACKER_DIR / "virtualbox-aarch64.pkrvars.hcl").as_posix()))
    if provider == "virtualbox" and ARCH == "x86_64":
        args.append("-var=vboxmanage={}".format(json.dumps(VBOXMANAGE)))
        # For Linux, bento attaches the disk and ISO through VirtioSCSI, which on VirtualBox
        # 7.0 throws write I/O errors under load (a bevymaster's disk went read-only
        # mid-apt-install); SATA (AHCI) is VirtualBox's well-tested controller, and
        # bento's own choice for Windows.
        args.append("-var=vbox_hard_drive_interface=sata")
        args.append("-var=vbox_iso_interface=sata")
    if provider == "virtualbox" and os_name == "windows":
        # "Press any key to boot from CD" shows from about 3 to 8 seconds after power-on; bento
        # presses its keys at 10, which leaves the VM in the firmware menu until WinRM times
        # out. Press the space bar every second from the start instead: Setup ignores extra ones.
        args.append("-var=vbox_boot_wait=1s")
        args.append("-var=vbox_boot_command={}".format(json.dumps(["<spacebar><wait1>"] * 12)))
    if provider == "hyperv":
        args.append("-var=hyperv_switch_name={}".format(switch_name))
    if provider == "hyperv" and os_name == "ubuntu":
        # Our own autoinstall files (packer/http/), which install hv-kvp-daemon into the
        # installed system. Without it Packer never learns the VM's IP on Hyper-V and
        # times out waiting for SSH. See packer/http/ubuntu/user-data.
        args.append("-var=http_directory={}".format((PACKER_DIR / "http").as_posix()))
    args.append(PACKER_TEMPLATES)

    print('\n=== Building {} {} for {} ({}) ==='.format(
        os_name, version, provider, BUILD_NOTES[os_name]), flush=True)
    # Full Packer debug log per build, kept next to the boxes: it shows whether the
    # installer fetched its autoinstall file, and what Packer waited on.
    BOXES_DIR.mkdir(exist_ok=True)
    log_path = BOXES_DIR / "packer-{}-{}-{}.log".format(os_name, version, provider)
    env = dict(os.environ, PACKER_LOG="1", PACKER_LOG_PATH=str(log_path))
    print("(Packer debug log: {})".format(log_path), flush=True)
    result = subprocess.run(args, cwd=str(var_file.parent), env=env)
    if result.returncode != 0:
        print('Build FAILED for {} {} / {}.'.format(os_name, version, provider))
        return False

    box_file = BENTO_DIR / "builds" / "build_complete" / "{}-{}-{}.{}.box".format(
        os_name, version, ARCH, provider)
    if not box_file.exists():
        print('ERROR: build reported success but the expected box file is missing: {}'.format(box_file))
        return False

    BOXES_DIR.mkdir(exist_ok=True)
    kept = BOXES_DIR / box_file.name
    shutil.move(str(box_file), str(kept))
    box_file = kept
    box_name = "salt-bevy/{}-{}".format(os_name, version)
    print('Registering "{}" as {} ({})...'.format(box_file, box_name, provider))
    subprocess.run(["vagrant", "box", "add", str(box_file), "--name", box_name,
                     "--provider", provider, "--force"], check=True)
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--versions", nargs="+",
                         help="Ubuntu versions to build (default: 24.04 26.04, or none with --windows)")
    parser.add_argument("--windows", nargs="+", metavar="VERSION", default=[],
                         help="Windows Server versions to build, e.g. 2022")
    parser.add_argument("--providers", nargs="+", choices=sorted(PROVIDER_SOURCES),
                         help="default: auto-detect installed hypervisors")
    parser.add_argument("--switch", default=os.environ.get("HYPERV_SWITCH", "Default Switch"),
                         help='Hyper-V virtual switch to bridge to (default: "Default Switch"); '
                              'ignored unless building for --providers hyperv')
    parser.add_argument("--keep-on-error", action="store_true",
                         help="on a failed build, leave the VM in place for inspection "
                              "(packer -on-error=abort); delete it by hand afterwards")
    args = parser.parse_args()

    ubuntu_versions = args.versions or ([] if args.windows else ["24.04", "26.04"])
    builds = [("ubuntu", v) for v in ubuntu_versions] + [("windows", v) for v in args.windows]

    providers = args.providers or detect_providers()
    if not providers:
        sys.exit("ERROR: no supported hypervisor providers were detected on this machine "
                  "(checked for VirtualBox, VMware Workstation, Hyper-V). Pass --providers explicitly.")
    print('Building for providers: {}'.format(', '.join(providers)))

    if "hyperv" in providers and os.name == 'nt':
        # noinspection PyUnresolvedReferences
        from windows_sudo import sudo
        if not sudo.isUserAdmin():
            print('Hyper-V VM creation requires elevation -- requesting it now...')
            sys.exit(sudo.runAsAdmin([os.path.abspath(__file__)] + sys.argv[1:], python_shell=True) or 0)

    ensure_bento()

    failures = []
    for os_name, version in builds:
        for provider in providers:
            if not build_one(os_name, version, provider, args.switch, args.keep_on_error):
                failures.append((os_name, version, provider))

    if failures:
        print('\nFAILED: {}'.format(failures))
        sys.exit(1)
    print('\nDone. Registered boxes are visible via "vagrant box list".')


if __name__ == "__main__":
    main()
