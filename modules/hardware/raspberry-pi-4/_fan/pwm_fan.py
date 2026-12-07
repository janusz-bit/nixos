"""Wentylator PWM (Waveshare) na GPIO 14 według temperatury SoC.

Uruchamia go usługa pwm-fan (modules/hardware/raspberry-pi-4/fan.nix).
Gdy temperatury nie da się odczytać, wentylator kręci się na 100%:
brak odczytu nie może oznaczać wyłączonego chłodzenia.
"""

import signal
import sys
import threading

import RPi.GPIO as GPIO

FAN_PIN = 14  # BCM 14 = fizyczny pin 8 (TXD)
PWM_HZ = 50
TEMP_FILE = "/sys/class/thermal/thermal_zone0/temp"
INTERVAL_S = 5
HYSTERESIS_C = 3.0


def duty_cycle(temp, current):
    """Wypełnienie PWM w procentach dla temperatury w °C z histerezą (None: 100%)."""
    if temp is None or temp >= 60.0:
        return 100
    if current == 100 and temp >= 60.0 - HYSTERESIS_C:
        return 100
    if temp >= 48.0:
        return 50
    if current >= 50 and temp >= 48.0 - HYSTERESIS_C:
        return 50
    return 0


def read_temp():
    try:
        with open(TEMP_FILE) as f:
            return float(f.read()) / 1000.0
    except (OSError, ValueError):
        return None


def main():
    stop_event = threading.Event()

    def handle_signal(_signum, _frame):
        stop_event.set()

    signal.signal(signal.SIGTERM, handle_signal)
    signal.signal(signal.SIGINT, handle_signal)

    GPIO.setwarnings(False)
    GPIO.setmode(GPIO.BCM)
    GPIO.setup(FAN_PIN, GPIO.OUT)
    pwm = GPIO.PWM(FAN_PIN, PWM_HZ)
    current_duty = 0
    pwm.start(current_duty)
    failing = False
    try:
        while not stop_event.is_set():
            temp = read_temp()
            if (temp is None) != failing:
                failing = temp is None
                state = "brak odczytu temperatury, 100%" if failing else "odczyt temperatury wrócił"
                print(f"pwm-fan: {state}", file=sys.stderr, flush=True)
            next_duty = duty_cycle(temp, current_duty)
            if next_duty != current_duty:
                pwm.ChangeDutyCycle(next_duty)
                current_duty = next_duty
            stop_event.wait(INTERVAL_S)
    finally:
        pwm.stop()
        GPIO.cleanup()


if __name__ == "__main__":
    main()
