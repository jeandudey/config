

# Appended to labgrid/util/helper.py by modules/labgrid.nix.
def get_exporter_port():
    """Return an unused port from LG_EXPORTER_PORT_RANGE ("first-last")."""
    first, last = map(int, os.environ["LG_EXPORTER_PORT_RANGE"].split("-"))
    for port in range(first, last + 1):
        with closing(socket(AF_INET, SOCK_STREAM)) as s:
            try:
                s.bind(("", port))
            except OSError:
                continue
            return port
    raise RuntimeError(f"no free port in LG_EXPORTER_PORT_RANGE {first}-{last}")
