# Jellyfin usage: who watches what, when and how (replaces Jellystat).
# Source: the "Jellyfin" Infinity datasource (modules/grafana.nix), i.e.
# Jellyfin's own API on arr:
#   - /Sessions, /Items/Counts and /Users for "right now", the library size
#     and the Viewer picker
#   - the Playback Reporting plugin's SQL endpoint for the history. It is
#     SQLite over its PlaybackActivity table: DateCreated (local time),
#     UserId (sent back as the user name), ItemType, ItemId, ItemName
#     ("Series - s01e02 - Title" for episodes), ClientName, DeviceName,
#     PlaybackMethod, PlayDuration (seconds).
# Every history panel follows the time range and the Viewer picker.
#
# Infinity's backend parser reads `root_selector` as a gjson path first and
# only falls back to JSONata when that fails; `{...}` and `[...]` mean
# something to gjson, so the JSONata here always starts with a function
# call ($map / $filter) or `results ~>`.
{ d, ... }:
let
  ds = {
    type = "yesoreyeram-infinity-datasource";
    uid = "jellyfin";
  };
  api = "http://arr:8096";

  # ---- queries ----

  # Column list: { name; num ? false; }. Declaring them keeps their order
  # (Infinity sorts fields by name otherwise) and gives empty results a shape.
  col = name: { inherit name; };
  num = name: { inherit name; num = true; };
  infinityColumns = map (c: {
    selector = c.name;
    text = c.name;
    type = if c.num or false then "number" else "string";
  });

  base = {
    datasource = ds;
    refId = "A";
    type = "json";
    source = "url";
    parser = "backend";
    format = "table";
  };

  # GET an API path; `select` is JSONata turning the response into rows.
  get = path: columns: select:
    base
    // {
      url = "${api}${path}";
      url_options.method = "GET";
      root_selector = select;
      columns = infinityColumns columns;
    };

  # Playback history: one SQL query, one column per selected value, in order.
  sqlBody = query: {
    url = "${api}/user_usage_stats/submit_custom_query";
    url_options = {
      method = "POST";
      body_type = "raw";
      body_content_type = "application/json";
      data = builtins.toJSON {
        CustomQueryString = query;
        ReplaceUserId = true;
      };
    };
  };
  # [["deds", "3"], ...] -> [{"Viewer": "deds", "Plays": 3}, ...]
  rowsAs = columns:
    let
      field = i: c:
        let v = "$r[${toString i}]";
        in ''"${c.name}": ${if c.num or false then "(${v} = \"\" ? null : $number(${v}))" else v}''; # SQL NULL comes back as ""
      fields = builtins.concatStringsSep ", " (builtins.genList (i: field i (builtins.elemAt columns i)) (builtins.length columns));
    in
    "results ~> $map(function($r) { { ${fields} } })";
  sql = columns: query:
    base
    // sqlBody query
    // {
      root_selector = rowsAs columns;
      columns = infinityColumns columns;
    };

  # Plays in the time range by the picked viewers. Movies and episodes only:
  # intros (Local Intros plugin) and live TV are left out. The filter is on
  # the raw UserId (the picker's values are Jellyfin user ids).
  range = "DateCreated >= '\${__from:date:YYYY-MM-DD HH:mm:ss}' AND DateCreated <= '\${__to:date:YYYY-MM-DD HH:mm:ss}'";
  plays = "FROM PlaybackActivity WHERE ItemType IN ('Movie', 'Episode') AND ${range} AND UserId IN (\${viewer:sqlstring})";
  hours = "ROUND(SUM(PlayDuration) / 3600.0, 1)";
  series = "SUBSTR(ItemName, 1, INSTR(ItemName, ' - s') - 1)";
  episode = "SUBSTR(ItemName, INSTR(ItemName, ' - s') + 3)"; # "s01e02 - Title"
  title = "CASE WHEN ItemType = 'Episode' THEN ${series} ELSE ItemName END";
  when = "SUBSTR(MAX(DateCreated), 1, 16)"; # "2026-12-09 21:04"

  # Hours per title and viewer, pivoted to one row per title with one
  # column per viewer (for stacked bars). Titles ordered by total hours.
  byViewer = label: titleExpr: filter: limit:
    base
    // sqlBody ''
      SELECT ${titleExpr}, UserId, ${hours}
      ${plays} AND ${filter}
      GROUP BY 1, 2 ORDER BY SUM(SUM(PlayDuration)) OVER (PARTITION BY ${titleExpr}) DESC''
    // {
      root_selector = ''
        $map(results, function($r) { { "t": $r[0], "u": $r[1], "h": $number($r[2]) } })
          ~> (function($rows) {
            $map($distinct($rows.t)[[0..${toString (limit - 1)}]], function($t) {
              $merge([{ "${label}": $t }, $rows[t = $t]{ u: h }])
            })
          })'';
    };

  # ---- panels ----

  # Infinity hands JSONata rows over with fields sorted by name: put them
  # back in the declared column order.
  ordered = target:
    if target ? columns then
      [
        {
          id = "organize";
          options.indexByName = builtins.listToAttrs (
            builtins.genList (i: {
              name = (builtins.elemAt target.columns i).text;
              value = i;
            }) (builtins.length target.columns)
          );
        }
      ]
    else
      [ ];

  panel = type: title: gridPos: target: extra:
    d.set extra {
      inherit type title gridPos;
      datasource = ds;
      targets = [ target ];
      transformations = ordered target;
    };

  # Big numbers, one per field of the (single) row.
  stats = title: gridPos: target:
    panel "stat" title gridPos target {
      options = {
        colorMode = "background";
        graphMode = "none";
        textMode = "value_and_name";
        reduceOptions = {
          calcs = [ "lastNotNull" ];
          fields = "/.*/";
        };
      };
      fieldConfig.defaults.thresholds = {
        mode = "absolute";
        steps = d.neutral;
      };
    };

  table = title: gridPos: target: extra:
    panel "table" title gridPos target (d.set extra {
      options = {
        showHeader = true;
        cellHeight = "sm";
      };
    });

  # Bars from a label column + number column(s); more than one number
  # column = one colour each, stacked.
  barchart = title: gridPos: target: extra:
    panel "barchart" title gridPos target (d.set extra {
      options = {
        orientation = "horizontal";
        showValue = "auto";
        stacking = "normal";
        legend = {
          showLegend = true;
          displayMode = "list";
          placement = "bottom";
        };
        xTickLabelSpacing = 0;
        xTickLabelMaxLength = 40;
      };
      fieldConfig.defaults = {
        color.mode = "palette-classic";
        custom.fillOpacity = 80;
      };
    });
  noLegend = { options.legend.showLegend = false; };

  pie = title: gridPos: target:
    panel "piechart" title gridPos target {
      options = {
        reduceOptions = {
          values = true;
          calcs = [ ];
        };
        pieType = "donut";
        legend = {
          displayMode = "table";
          placement = "right";
          values = [ "value" "percent" ];
        };
      };
    };

  override = name: properties: {
    matcher = {
      id = "byName";
      options = name;
    };
    inherit properties;
  };
  hoursUnit = name: override name [
    { id = "unit"; value = "h"; }
    { id = "decimals"; value = 1; }
  ];

  # Viewer picker, from Jellyfin's users: shows names, filters on ids.
  viewer = {
    type = "query";
    name = "viewer";
    label = "Viewer";
    datasource = ds;
    query = {
      queryType = "infinity";
      refId = "viewers";
      infinityQuery = get "/Users" [ (col "__text") (col "__value") ] ''
        $map($, function($u) { { "__text": $u.Name, "__value": $u.Id } })'';
    };
    refresh = 1; # on dashboard load
    sort = 5; # alphabetical, case-insensitive
    multi = true;
    includeAll = true;
    current = {
      text = [ "All" ];
      value = [ "$__all" ];
    };
  };
in
d.dashboard {
  uid = "jellyfin";
  title = "Jellyfin usage";
  from = "now-30d";
  links = [ (d.link "Jellyfin" "https://gaspar.cinelist.net") ];
  panels = [
    (d.row "Right now" 0)
    (table "Now playing" (d.pos 0 1 16 6)
      (get "/Sessions?activeWithinSeconds=600"
        [ (col "Viewer") (col "Watching") (num "Progress") (col "State") (col "Method") (col "Client") ]
        ''
          $filter($, function($s) { $exists($s.NowPlayingItem) })
            ~> $map(function($s) { {
              "Viewer": $s.UserName,
              "Watching": $s.NowPlayingItem.SeriesName
                ? $s.NowPlayingItem.SeriesName & " - " & $s.NowPlayingItem.Name
                : $s.NowPlayingItem.Name,
              "Progress": $s.PlayState.PositionTicks / $s.NowPlayingItem.RunTimeTicks,
              "State": $s.PlayState.IsPaused ? "paused" : "playing",
              "Method": $s.PlayState.PlayMethod,
              "Client": $s.Client & " (" & $s.DeviceName & ")"
            } })'')
      {
        fieldConfig.defaults.noValue = "Nothing playing";
        fieldConfig.overrides = [
          (override "Progress" [
            { id = "unit"; value = "percentunit"; }
            { id = "custom.cellOptions"; value = { type = "gauge"; mode = "basic"; }; }
            { id = "min"; value = 0; }
            { id = "max"; value = 1; }
          ])
        ];
      })
    (stats "Library" (d.pos 16 1 8 6)
      (get "/Items/Counts" [ (num "Movies") (num "Series") (num "Episodes") ] ''
        $map([$], function($c) { { "Movies": $c.MovieCount, "Series": $c.SeriesCount, "Episodes": $c.EpisodeCount } })''))

    (d.row "In this time range" 7)
    (stats "Totals" (d.pos 0 8 24 4)
      (sql [ (num "Plays") (num "Hours watched") (num "Viewers") (num "Series") (num "Episodes") (num "Movies") ] ''
        SELECT COUNT(*), IFNULL(${hours}, 0), COUNT(DISTINCT UserId),
               COUNT(DISTINCT CASE WHEN ItemType = 'Episode' THEN ${series} END),
               COUNT(DISTINCT CASE WHEN ItemType = 'Episode' THEN ItemId END),
               COUNT(DISTINCT CASE WHEN ItemType = 'Movie' THEN ItemId END)
        ${plays}''))

    (d.row "What is being watched" 12)
    (barchart "Top series: hours by viewer" (d.pos 0 13 12 12)
      (byViewer "Series" series "ItemType = 'Episode'" 15)
      { fieldConfig.defaults = { unit = "h"; decimals = 1; }; })
    (barchart "Top movies: hours by viewer" (d.pos 12 13 12 12)
      (byViewer "Movie" "ItemName" "ItemType = 'Movie'" 15)
      { fieldConfig.defaults = { unit = "h"; decimals = 1; }; })

    (d.row "Who watches what" 25)
    # one line per viewer: their most recent play
    (table "Last watched by each viewer" (d.pos 0 26 24 7)
      (sql [ (col "Viewer") (col "Last watched") (col "Title") (col "Client") (num "Plays") (num "Hours") ] ''
        SELECT UserId, ${when}, ItemName, ClientName || ' (' || DeviceName || ')', COUNT(*), ${hours}
        ${plays} GROUP BY 1 ORDER BY 2 DESC'')
      { fieldConfig.overrides = [ (hoursUnit "Hours") ]; })
    # every series/movie per viewer; viewers by recent activity, then
    # their titles by last watched
    (table "Series and movies per viewer" (d.pos 0 33 24 14)
      (sql [ (col "Viewer") (col "Title") (col "Type") (num "Episodes") (num "Hours") (col "Last watched") (col "Up to") ] ''
        SELECT UserId, ${title},
               CASE WHEN ItemType = 'Episode' THEN 'Series' ELSE 'Movie' END,
               CASE WHEN ItemType = 'Episode' THEN COUNT(DISTINCT ItemId) END,
               ${hours}, ${when},
               CASE WHEN ItemType = 'Episode' THEN ${episode} ELSE ''' END
        ${plays} GROUP BY 1, 2
        ORDER BY MAX(MAX(DateCreated)) OVER (PARTITION BY UserId) DESC, MAX(DateCreated) DESC'')
      {
        fieldConfig.overrides = [
          (hoursUnit "Hours")
          (override "Viewer" [ { id = "custom.width"; value = 110; } ])
          (override "Type" [ { id = "custom.width"; value = 80; } ])
          (override "Episodes" [ { id = "custom.width"; value = 90; } ])
        ];
      })

    (d.row "Activity" 47)
    # days as labels (local dates as stored), so days without plays are skipped
    (barchart "Hours watched per day" (d.pos 0 48 16 8)
      (sql [ (col "Day") (num "Hours") ] "SELECT STRFTIME('%d/%m', DateCreated), ${hours} ${plays} GROUP BY DATE(DateCreated) ORDER BY DATE(DateCreated)")
      (d.set noLegend { options = { orientation = "vertical"; xTickLabelSpacing = 100; }; fieldConfig.defaults.unit = "h"; }))
    (barchart "Hours watched by viewer" (d.pos 16 48 8 8)
      (sql [ (col "Viewer") (num "Hours") ] "SELECT UserId, ${hours} ${plays} GROUP BY 1 ORDER BY 2 DESC")
      (d.set noLegend { fieldConfig.defaults.unit = "h"; }))
    (barchart "Plays by hour of day" (d.pos 0 56 12 8)
      (sql [ (col "Hour") (num "Plays") ] "SELECT STRFTIME('%H', DateCreated) || 'h', COUNT(*) ${plays} GROUP BY 1 ORDER BY 1")
      (d.set noLegend { options.orientation = "vertical"; }))
    # transcoding is what costs CPU (no GPU on pve)
    (pie "Playback method" (d.pos 12 56 6 8)
      (sql [ (col "Method") (num "Plays") ] ''
        SELECT CASE
                 WHEN PlaybackMethod NOT LIKE 'Transcode%' THEN 'Direct play'
                 WHEN PlaybackMethod LIKE '%v:direct%' THEN 'Transcode (audio only)'
                 ELSE 'Transcode (video)'
               END, COUNT(*)
        ${plays} GROUP BY 1''))
    (pie "Clients" (d.pos 18 56 6 8)
      (sql [ (col "Client") (num "Plays") ] "SELECT ClientName, COUNT(*) ${plays} GROUP BY 1 ORDER BY 2 DESC"))

    (d.row "History" 64)
    (table "Recent plays" (d.pos 0 65 24 12)
      (sql [ (col "When") (col "Viewer") (col "Title") (col "Client") (col "Device") (col "Method") (num "Watched") ] ''
        SELECT SUBSTR(DateCreated, 1, 16), UserId, ItemName, ClientName, DeviceName, PlaybackMethod, PlayDuration
        ${plays} ORDER BY DateCreated DESC LIMIT 200'')
      { fieldConfig.overrides = [ (override "Watched" [ { id = "unit"; value = "s"; } ]) ]; })
  ];
}
// {
  templating.list = [ viewer ];
}
