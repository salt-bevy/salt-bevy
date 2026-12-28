---
# Salt state for installing the chocolatey installation tool
#
{# using cmd.run rather than module.run to get an extra layer of isolation #}
install_chocolatey:
  cmd.run:
    - name: salt-call chocolatey.bootstrap
    # Chocolatey 2 removed `choco list --lo`; any choco command shows it is installed.
    - unless: choco --version
...
