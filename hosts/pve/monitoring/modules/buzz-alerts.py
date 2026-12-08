# Alertmanager webhook -> one readable message -> Buzz workflow webhook.
#
# Buzz workflows only read top-level JSON fields, and Alertmanager's payload
# keeps everything useful nested. This flattens it into {"message": ...}; the
# workflow posts "{{trigger.message}}". Not "text": that name is a built-in
# Buzz trigger field (empty for webhooks) and shadows the body field.
import json
import os
import urllib.request
from datetime import datetime
from http.server import BaseHTTPRequestHandler, HTTPServer

BUZZ_WEBHOOK = os.environ["BUZZ_WEBHOOK"]
PORT = int(os.environ.get("PORT", "9095"))
# Labels not shown as chips: already in the title or summary, or internal
# (exportarr's health labels: url, source, type, wikiurl -> the "docs" link).
HIDDEN_LABELS = {
    "alertname", "instance", "message", "issue", "object",
    "url", "source", "type", "wikiurl",
}


def local_time(ts):
    return datetime.fromisoformat(ts).astimezone().strftime("%d/%m %H:%M")


# Buzz renders markdown: bold title, `label` chips, blank lines between blocks.
#
#   🔴 **Firing · ArrHealthIssue** on `arr`
#
#   radarr: Allowed Hosts is not configured, ...
#   `job=exportarr-radarr` `severity=warning` · since 08/12 11:48 · [docs](...)
#
#   [Open in Prometheus](...)
def render(payload):
    firing = payload["status"] == "firing"
    alerts = payload["alerts"]
    group = payload.get("groupLabels", {})

    title = f"{'🔴 **Firing' if firing else '✅ **Resolved'} · {group.get('alertname', 'alert')}**"
    if "instance" in group:
        title += f" on `{group['instance']}`"
    if len(alerts) > 1:
        title += f" ({len(alerts)})"
    blocks = [title]

    for alert in alerts:
        labels = alert["labels"]
        summary = alert.get("annotations", {}).get("summary", labels["alertname"])
        details = [" ".join(f"`{k}={v}`" for k, v in sorted(labels.items()) if k not in HIDDEN_LABELS)]
        if firing:
            details.append(f"since {local_time(alert['startsAt'])}")
        else:
            details.append(f"resolved {local_time(alert['endsAt'])}")
        if "wikiurl" in labels:
            details.append(f"[docs]({labels['wikiurl']})")
        blocks.append(f"{summary}\n{' · '.join(d for d in details if d)}")

    source = alerts[0].get("generatorURL") if alerts else None
    if source:
        blocks.append(f"[Open in Prometheus]({source})")
    return "\n\n".join(blocks)


def send_to_buzz(text):
    request = urllib.request.Request(
        BUZZ_WEBHOOK,
        data=json.dumps({"message": text}).encode(),
        headers={
            "Content-Type": "application/json",
            # Cloudflare in front of Buzz blocks Python's default User-Agent (403)
            "User-Agent": "homelab-alerts/1.0",
        },
    )
    urllib.request.urlopen(request, timeout=10).close()


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        try:
            payload = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            send_to_buzz(render(payload))
            self.send_response(200)
        except Exception as error:  # Alertmanager retries on 5xx
            self.log_error("forward failed: %s", error)
            self.send_response(502)
        self.end_headers()


HTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
