# Exportarr "Media Dashboard" (examples/grafana/dashboard2.json), trimmed to
# the apps on arr: drop SABnzbd/Lidarr/Readarr and the kubernetes-only panels.
def unused: test("sabnzbd|lidarr|readarr|container_|up\\{job=");
def bad: [.. | .expr? | select(type == "string")] | any(unused);
.panels |= map(
    select((.type == "row" and (.title | test("SABnzbd|Lidarr|Readarr"))) | not)
  | select(.type == "row" or (bad | not))
  | if .panels then .panels |= map(select(bad | not)) else . end
)
| .templating.list |= map(select(.name | test("sabnzbd|lidarr|readarr") | not))
| .uid = "exportarr-media"
| .title = "Media (*arr)"
# Bazarr's panels are loose (the other apps' are inside collapsed rows) and
# their positions overlap: fold them into the Bazarr row, rows in order.
| (.panels | map(select(.type != "row"))) as $loose
| .panels |= (
    map(select(.type == "row"))
  | to_entries
  | map(.value + { gridPos: (.value.gridPos + { y: .key }) }
      | if (.title | test("Bazarr")) then .panels = $loose | .collapsed = true else . end)
)
