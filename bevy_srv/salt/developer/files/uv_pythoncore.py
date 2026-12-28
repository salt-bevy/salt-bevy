"""Lets a Python from uv start inside another program, such as cscript, through COM.

Before Python 3.11, that needs the "PythonCore" registry entry which python.org's installer writes
and uv does not: it is how python3x.dll finds its library when the program is not python.exe.
Run it with the Python concerned, as the user who will use it. Used by developer.uv_pythons.

  uv_pythoncore.py          write the entry
  uv_pythoncore.py --check  exit 0 if there is nothing to do
"""
import os
import sys
import winreg

VERSION_KEY = "Software\\Python\\PythonCore\\" + sys.winver  # e.g. 3.9, or 3.9-32
WANTED = ";".join(os.path.join(sys.base_prefix, d) for d in ("Lib", "DLLs"))


def value(root, name):
    try:
        return winreg.QueryValue(root, VERSION_KEY + "\\" + name)
    except OSError:
        return None


for root in (winreg.HKEY_CURRENT_USER, winreg.HKEY_LOCAL_MACHINE):
    if value(root, "InstallPath"):
        print("left alone: another Python", sys.winver, "is installed in", value(root, "InstallPath"))
        sys.exit(0)
if value(winreg.HKEY_CURRENT_USER, "PythonPath") == WANTED:
    print("already set:", WANTED)
elif "--check" in sys.argv:
    sys.exit(1)
else:
    winreg.SetValue(winreg.HKEY_CURRENT_USER, VERSION_KEY + "\\PythonPath", winreg.REG_SZ, WANTED)
    print("set:", WANTED)
