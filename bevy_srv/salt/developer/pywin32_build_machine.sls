---
# Salt state for provisioning a Windows machine to build pywin32
#
# So far: the Visual Studio 2022 Build Tools, with ATL, MFC and the Windows SDK.
# TODO: Still to come, to match current pywin32 practice:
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
  - windows.vs2022_build_tools
...
