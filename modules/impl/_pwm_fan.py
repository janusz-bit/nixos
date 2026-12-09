"""Wentylator PWM (Waveshare) na GPIO 14 według temperatury SoC (brak odczytu -> 100%)."""

import signal
import sys
import threading

import RPi.GPIO as GPIO

FAN_PIN, PWM_HZ, INTERVAL_S, HYST = 14, 50, 5, 3.0
TEMP_FILE = "/sys/class/thermal/thermal_zone0/temp"


def duty_cycle(temp, cur):
    if temp is None or temp >= 60.0 or (cur == 100 and temp >= 60.0 - HYST):
        return 100
    if temp >= 48.0 or (cur >= 50 and temp >= 48.0 - HYST):
        return 50
    return 0


def read_temp():
    try:
        with open(TEMP_FILE) as f:
            return float(f.read()) / 1000.0
    except (OSError, ValueError):
        return None


def main():
    stop = threading.Event()
    for sig in (signal.SIGTERM, signal.SIGINT):
        signal.signal(sig, lambda *_: stop.set())

    GPIO.setwarnings(False)
    GPIO.setmode(GPIO.BCM)
    GPIO.setup(FAN_PIN, GPIO.OUT)
    pwm = GPIO.PWM(FAN_PIN, PWM_HZ)
    duty, failing = 0, False
    pwm.start(duty)
    try:
        while not stop.is_set():
            temp = read_temp()
            if (temp is None) != failing:
                failing = temp is None
                print(f"pwm-fan: {'brak odczytu, 100%' if failing else 'odczyt wrócił'}", file=sys.stderr, flush=True)
            nxt = duty_cycle(temp, duty)
            if nxt != duty:
                pwm.ChangeDutyCycle(nxt)
                duty = nxt
            stop.wait(INTERVAL_S)
    finally:
        pwm.stop()
        GPIO.cleanup()


if __name__ == "__main__":
    main()
