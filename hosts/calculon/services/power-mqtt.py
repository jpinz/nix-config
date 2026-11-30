import json
import logging
import math
import os
import time
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import urlopen

import paho.mqtt.client as mqtt


BROKER = "192.168.1.233"
BASE_TOPIC = "calculon/power"
SENSORS = {
    "cpu": ("CPU package power", "rate(calculon_cpu_package_energy_joules_total[2m])"),
    "gpu": ("GPU power", "nvidia_smi_power_draw_watts"),
}


def on_connect(client, userdata, flags, reason_code, properties):
    if reason_code.is_failure:
        logging.error("MQTT connection refused: %s", reason_code)
        return
    for sensor, (name, _) in SENSORS.items():
        payload = {
            "name": name,
            "unique_id": f"calculon_{sensor}_power",
            "state_topic": f"{BASE_TOPIC}/{sensor}",
            "availability_topic": f"{BASE_TOPIC}/availability",
            "expire_after": 120,
            "device_class": "power",
            "state_class": "measurement",
            "unit_of_measurement": "W",
            "device": {"identifiers": ["calculon_power"], "name": "Calculon"},
            "origin": {"name": "Calculon power monitor"},
        }
        client.publish(f"homeassistant/sensor/calculon_{sensor}_power/config", json.dumps(payload), qos=1, retain=True)
    client.publish(f"{BASE_TOPIC}/availability", "online", qos=1, retain=True)


def read_power(query):
    params = urlencode({"query": query})
    with urlopen(f"http://127.0.0.1:9090/api/v1/query?{params}", timeout=5) as response:
        result = json.load(response)
    values = result["data"]["result"]
    if result["status"] != "success" or len(values) != 1:
        raise ValueError("expected exactly one power reading")
    value = float(values[0]["value"][1])
    if not math.isfinite(value) or value < 0:
        raise ValueError("invalid power reading")
    return round(value, 2)


def main():
    logging.basicConfig(level=logging.INFO)
    password = (Path(os.environ["CREDENTIALS_DIRECTORY"]) / "mqtt-password").read_text().rstrip("\r\n")
    client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id="calculon-power")
    client.username_pw_set("calculon", password)
    client.will_set(f"{BASE_TOPIC}/availability", "offline", qos=1, retain=True)
    client.on_connect = on_connect
    client.connect_async(BROKER, 1883, keepalive=60)
    client.loop_start()
    while True:
        if client.is_connected():
            for sensor, (_, query) in SENSORS.items():
                try:
                    client.publish(f"{BASE_TOPIC}/{sensor}", str(read_power(query)), qos=1)
                except (OSError, ValueError, KeyError, TypeError) as error:
                    logging.warning("Cannot read %s power: %s", sensor, error)
        time.sleep(30)


if __name__ == "__main__":
    main()