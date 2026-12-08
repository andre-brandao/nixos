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
SHOWN_IN_TITLE = {"alertname", "instance"}


def local_time(ts):
    return datetime.fromisoformat(ts).astimezone().strftime("%d/%m %H:%M")


def render(payload):
    firing = payload["status"] == "firing"
    alerts = payload["alerts"]
    icon = "🔴" if firing else "✅"
    title = " · ".join(payload.get("groupLabels", {}).values())
    lines = [f"{icon} [{payload['status'].upper()}:{len(alerts)}] {title}"]

    for alert in alerts:
        labels = alert["labels"]
        summary = alert.get("annotations", {}).get("summary", labels["alertname"])
        details = [f"{k}={v}" for k, v in sorted(labels.items()) if k not in SHOWN_IN_TITLE]
        if firing:
            details.append(f"since {local_time(alert['startsAt'])}")
        else:
            details.append(f"resolved {local_time(alert['endsAt'])}")
        lines.append(f"• {summary}")
        lines.append(f"   {' · '.join(details)}")

    source = alerts[0].get("generatorURL") if alerts else None
    if source:
        lines.append(f"🔗 {source}")
    return "\n".join(lines)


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
