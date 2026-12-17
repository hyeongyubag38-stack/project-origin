# ORIGIN ESP32 — single-board experiment
2026-12-17: user selected one existing ESP32 board, no extra purchase. This is a separate MCU reference experiment, not an FPGA or GPU implementation.

## v0.1 setup
1. Connect the ESP32 itself by a micro-USB data cable to the laptop. Do not connect a second power supply or external GPIO devices.
2. Arduino IDE 2: Preferences > Additional Boards Manager URLs: https://espressif.github.io/arduino-esp32/package_esp32_index.json . Boards Manager: install esp32 by Espressif Systems.
3. Select DOIT ESP32 DEVKIT V1 or ESP32 Dev Module (classic ESP32 inferred from photo; confirm printed CHIP). Select detected COM port. If available select CPU Frequency 80 MHz and upload speed 115200.
4. Open origin_esp32_v01/origin_esp32_v01.ino and upload. This replaces the currently installed sketch; preserve it first if needed. If upload fails at Connecting, try holding BOOT until writing starts.
5. Open Serial Monitor at 115200 baud. Send i to identify chip; send t once to run MAC check. Send s to stop during testing. If abnormal heat, smell, or repeated reset, unplug USB immediately.

## v0.1 validation
No auto-start or radio initialization. Requests 80 MHz, verifies actual clock and refuses test if not confirmed. One application task runs a bounded test of 65,536 signed INT8 operand pairs against int64 reference and six fixed sign/wrap edge checks. Accumulator arithmetic is modulo 2^32. Expected CHECKSUM=16384, MISMATCHES=0, EDGE_ERRORS=0, ORIGIN MAC PASS. Stops between rows on request or 3-second wall deadline, yields between rows, 5-second cooldown between runs. No temperature sensor/automatic thermal shutdown, no watchdog changes. Wall time includes test reference and yielding: not throughput or RTL timing. Actual board upload, thermal measurement and run not yet performed. Other RTOS tasks may still run on second core.

Next: verify reported model/core count and real serial output. Then v0.2 independent matrix reference and reproducible single-core timing, later dual-core comparison at controlled workload. Do not increase clock/load before baseline results.
