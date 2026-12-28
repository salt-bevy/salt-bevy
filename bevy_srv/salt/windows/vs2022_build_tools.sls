---
# Salt state for installing the Visual Studio 2022 C++ command line build tools:
# MSVC v143 for x64 and x86, MSBuild, ATL, MFC and the Windows SDK (which has midl).
# These are what pywin32 needs; see "For Visual Studio 2022" in its build_env.md.
#
# It can be installed beside older versions of Visual Studio.
# It is a download of several GB, and Windows may need a restart afterward.
#
# Pillar:
#   vs2022_extra_components -- list of more component IDs to install, default none.
#     For example, to cross-compile for ARM64:
#       - Microsoft.VisualStudio.Component.VC.Tools.ARM64
#       - Microsoft.VisualStudio.Component.VC.ATL.ARM64
#       - Microsoft.VisualStudio.Component.VC.MFC.ARM64
#   IDs: https://learn.microsoft.com/visualstudio/install/workload-component-id-vs-build-tools?view=vs-2022
#
{% if grains['os'] != 'Windows' %}
sorry_vs2022_Windows_only:
  test.fail_without_changes:
    - name: 'Sorry: Visual Studio Build Tools can only be installed on Windows'
    - failhard: True
{% else %}

{% set components = [
  'Microsoft.VisualStudio.Component.VC.Tools.x86.x64',
  'Microsoft.VisualStudio.Component.VC.ATL',
  'Microsoft.VisualStudio.Component.VC.ATLMFC',
  'Microsoft.VisualStudio.Component.Windows11SDK.26100',
  ] + salt['pillar.get']('vs2022_extra_components', []) %}
{% set vs_root = 'C:\\Program Files (x86)\\Microsoft Visual Studio' %}
{% set install_path = vs_root ~ '\\2022\\BuildTools' %}

{# Succeeds only when a single VS 2022 Build Tools installation has the workload and every component. #}
{% set check %}
powershell -NoProfile -Command "if (& '{{ vs_root }}\Installer\vswhere.exe' -products Microsoft.VisualStudio.Product.BuildTools -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Workload.VCTools {{ components | join(' ') }} -property installationPath) { exit 0 } else { exit 1 }"
{% endset %}

include:
  - windows.install_chocolatey

visualstudio2022buildtools:
  chocolatey.installed:
    - execution_timeout: '7200'
    - require:
      - install_chocolatey

# "force" is for a machine that has the package but not all of the components.
# Without --installPath, the package does nothing (and reports success) when any one of the
# components is already installed.
visualstudio2022-workload-vctools:
  chocolatey.installed:
    - force: True
    - package_args: {{ ('--installPath ' ~ install_path ~ ' --add ' ~ components | join(' --add ')) | yaml_dquote }}
    - execution_timeout: '7200'
    - unless: {{ check | trim | yaml_dquote }}
    - require:
      - visualstudio2022buildtools

# Chocolatey can report success when the Visual Studio installer did not add everything.
vs2022_components_missing:
  cmd.run:
    - name: echo Visual Studio 2022 Build Tools lacks some of the requested components. & exit 1
    - unless: {{ check | trim | yaml_dquote }}
    - require:
      - visualstudio2022-workload-vctools
{% endif %} {# Windows #}
...
