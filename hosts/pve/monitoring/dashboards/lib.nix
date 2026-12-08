# Panel helpers for the dashboards in this folder (built in Nix, loaded by
# modules/grafana.nix). Each dashboard file is `{ lib, d }: <dashboard>`,
# where `d` is this set.
#
#   (d.stat "Players" (d.pos 0 1 4 4) "sum(minecraft_players_online)" d.neutral)
#   (d.graph "Tick rate" (d.pos 0 5 12 8) "none" [ (d.q "minecraft_tps" "TPS") ])
#   (d.set { fieldConfig.defaults.unit = "ms"; } <panel>)   # tweak anything
#
# Positions are Grafana's 24-column grid: pos x y width height.
{ lib }:
rec {
  ds = {
    type = "prometheus";
    uid = "prometheus";
  };

  pos = x: y: w: h: { inherit x y w h; };

  # One query: an expression and its legend ("{{label}}" picks a label).
  q = expr: legend: { inherit expr legend; };

  # Grafana targets need distinct refIds: A, B, C, ...
  targets = queries:
    lib.imap0 (i: query: {
      datasource = ds;
      inherit (query) expr;
      legendFormat = query.legend;
      refId = builtins.elemAt (lib.stringToCharacters "ABCDEFGHIJ") i;
    }) queries;

  # Deep-merge extra settings into a panel (unit, min/max, mappings, ...).
  set = attrs: panel: lib.recursiveUpdate panel attrs;

  # `links`: extra top-bar buttons, e.g. [ (link "BlueMap" "https://...") ]
  dashboard = { uid, title, panels, from ? "now-6h", links ? [ ] }: {
    inherit uid title panels;
    tags = [ "homelab" ];
    timezone = "browser";
    refresh = "1m";
    time = {
      inherit from;
      to = "now";
    };
    schemaVersion = 39;
    # "Dashboards" dropdown in the top bar, to jump to any dashboard
    links = [
      {
        title = "Dashboards";
        type = "dashboards";
        asDropdown = true;
        tags = [ ];
      }
    ]
    ++ links;
  };

  # A top-bar button to an outside page (opens in a new tab).
  link = title: url: {
    inherit title url;
    type = "link";
    icon = "external link";
    targetBlank = true;
  };

  # Section header across the full width.
  row = title: y: {
    type = "row";
    inherit title;
    gridPos = pos 0 y 24 1;
    collapsed = false;
    panels = [ ];
  };

  # ---- colours: threshold steps (value = where the colour starts) ----
  green0red1 = [
    { color = "green"; value = null; }
    { color = "red"; value = 1; }
  ];
  red0green1 = [
    { color = "red"; value = null; }
    { color = "green"; value = 1; }
  ];
  neutral = [ { color = "blue"; value = null; } ];

  # 1 = Online, 0 = Offline, coloured (for up{...})
  onlineStatus = {
    fieldConfig.defaults.mappings = [
      {
        type = "value";
        options = {
          "0" = { text = "Offline"; color = "red"; };
          "1" = { text = "Online"; color = "green"; };
        };
      }
    ];
  };

  # ---- panels ----

  # One big number, background coloured by `thresholds`.
  stat = title: gridPos: expr: thresholds: {
    type = "stat";
    inherit title gridPos;
    datasource = ds;
    targets = targets [ (q expr "") ];
    options = {
      colorMode = "background";
      graphMode = "none";
      reduceOptions.calcs = [ "lastNotNull" ];
    };
    fieldConfig.defaults.thresholds = {
      mode = "absolute";
      steps = thresholds;
    };
  };

  # Shows labels as text instead of the number, e.g. "{{city}}, {{country}}".
  labelStat = title: gridPos: expr: legend:
    set {
      options.textMode = "name";
      targets = targets [ (q expr legend) ];
    } (stat title gridPos expr neutral);

  # Lines over time; one or more queries.
  graph = title: gridPos: unit: queries: {
    type = "timeseries";
    inherit title gridPos;
    datasource = ds;
    targets = targets queries;
    fieldConfig.defaults = {
      inherit unit;
      custom.fillOpacity = 10;
    };
    options.legend = {
      displayMode = "list";
      placement = "bottom";
    };
  };

  # Horizontal bars, one per series (current value).
  bars = title: gridPos: unit: queries: {
    type = "bargauge";
    inherit title gridPos;
    datasource = ds;
    targets = targets queries;
    options = {
      displayMode = "gradient";
      orientation = "horizontal";
      reduceOptions.calcs = [ "lastNotNull" ];
    };
    fieldConfig.defaults = {
      inherit unit;
      thresholds = {
        mode = "absolute";
        steps = neutral;
      };
    };
  };

  # Percent bars: green < 70% < orange < 85% < red.
  percentBars = title: gridPos: queries:
    set {
      fieldConfig.defaults = {
        min = 0;
        max = 100;
        thresholds.steps = [
          { color = "green"; value = null; }
          { color = "orange"; value = 70; }
          { color = "red"; value = 85; }
        ];
      };
    } (bars title gridPos "percent" queries);

  # Current series as rows, showing only the given label columns.
  table = title: gridPos: expr: columns: {
    type = "table";
    inherit title gridPos;
    datasource = ds;
    targets = [
      ((builtins.head (targets [ (q expr "") ])) // {
        instant = true;
        range = false;
        format = "table";
      })
    ];
    transformations = [
      {
        id = "filterFieldsByName";
        options.include.names = columns;
      }
    ];
  };

  # Dial for a 0..1 ratio (shown as %): green < 70% < orange < 85% < red.
  gauge = title: gridPos: expr: {
    type = "gauge";
    inherit title gridPos;
    datasource = ds;
    targets = targets [ (q expr "") ];
    options.reduceOptions.calcs = [ "lastNotNull" ];
    fieldConfig.defaults = {
      unit = "percentunit";
      min = 0;
      max = 1;
      thresholds = {
        mode = "absolute";
        steps = loadSteps;
      };
    };
  };

  # Ratio colours (0..1): green, orange from 70%, red from 85%.
  loadSteps = [
    { color = "green"; value = null; }
    { color = "orange"; value = 0.7; }
    { color = "red"; value = 0.85; }
  ];

  # ---- joined table: one row per `key`, one column per query ----
  #
  #   summaryTable {
  #     title = "Hosts"; gridPos = pos 0 0 24 8; key = "instance";
  #     labels = "count by (instance) (node_uname_info)";  # rows (+ label columns)
  #     rename = { instance = "Host"; };
  #     columns = [ (column "Cores" "count by (instance) (...)") (column ... // { unit = "bytes"; }) ];
  #   }
  #
  # Each column query must return one series per key (use `... by (key)`).
  # Column options: unit, steps (coloured text, e.g. loadSteps), mappings.
  column = name: expr: { inherit name expr; };

  summaryTable = { title, gridPos, key, labels, columns, rename ? { } }: {
    type = "table";
    inherit title gridPos;
    datasource = ds;
    targets = map (c: {
      datasource = ds;
      inherit (c) expr;
      refId = c.name; # the column is called "Value #<refId>" before renaming
      instant = true;
      range = false;
      format = "table";
    }) ([ { name = "labels"; expr = labels; } ] ++ columns);
    transformations = [
      {
        id = "joinByField";
        options = {
          byField = key;
          mode = "outer";
        };
      }
      {
        id = "organize";
        options = {
          excludeByName = { "Value #labels" = true; };
          renameByName = rename // builtins.listToAttrs (map (c: lib.nameValuePair "Value #${c.name}" c.name) columns);
        };
      }
      {
        # one "Time N" column per query; none of them is useful here
        id = "filterFieldsByName";
        options.exclude.pattern = "^Time";
      }
    ];
    options = {
      showHeader = true;
      cellHeight = "sm";
    };
    fieldConfig.overrides = map (c: {
      matcher = {
        id = "byName";
        options = c.name;
      };
      properties =
        lib.optional (c ? unit) { id = "unit"; value = c.unit; }
        ++ lib.optional (c ? mappings) { id = "mappings"; value = c.mappings; }
        ++ lib.optional (c ? steps) {
          id = "thresholds";
          value = {
            mode = "absolute";
            inherit (c) steps;
          };
        }
        # coloured text for anything with colours (steps or mapped values)
        ++ lib.optional (c ? steps || c ? mappings) {
          id = "custom.cellOptions";
          value.type = "color-text";
        };
    }) columns;
  };

  # 1 = running (green), 0 = stopped (red), as coloured text in a table
  runningMappings = [
    {
      type = "value";
      options = {
        "0" = { text = "stopped"; color = "red"; };
        "1" = { text = "running"; color = "green"; };
      };
    }
  ];

  # ---- click-through links ----

  # A link on a panel (stat: shown when you click its value).
  withLink = title: url: set { fieldConfig.defaults.links = [ { inherit title url; } ]; };

  # Grafana Explore with `expr` as an instant query in a table: one row per
  # series, every label a column.
  explore = expr:
    "/explore?orgId=1&schemaVersion=1&panes="
    + lib.escapeURL (builtins.toJSON {
      a = {
        datasource = ds.uid;
        queries = [
          {
            refId = "A";
            datasource = ds;
            inherit expr;
            instant = true;
            range = false;
            format = "table";
          }
        ];
        range = {
          from = "now-1h";
          to = "now";
        };
      };
    });

  # ---- shared queries ----
  arrHealthIssues = ''{__name__=~"(sonarr|radarr|prowlarr|bazarr)_system_health_issues"} > 0'';
}
