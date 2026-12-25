---
# Salt state for provisioning a Windows machine to build pywin32
#
# TODO: Out of date (last changed 2020). Update to current pywin32 practice:
#   - current Visual Studio Build Tools (C++ workload and Windows SDK), not VS 2019
#   - drop vc4python: it is the Python 2.7 compiler
#   - Python 3 and uv, which pywin32 now builds with
#   See pywin32's .github/workflows/ for the current build setup.
#   (mhammond/pywin32#1495, which linked pywin32 to this state, was closed 2026-12-25.)
#
{% if grains['os'] != 'Windows' %}
sorry_Windows_only:
  test.fail_without_changes:
    - name: 'Sorry: pywin32 can only be built on a Windows operating system'
    - order: 1
    - failhard: True
{% endif %} {# Windows #}

include:
  - windows.vs2019_build_tools
  - windows.vc4python
...
