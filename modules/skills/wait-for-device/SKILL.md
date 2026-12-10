---
name: wait-for-device
description: Default policy whenever a required machine, linked T3 Code environment, remote host, simulator/emulator host, or physical device is currently unavailable, offline, or unreachable (for example, t3_environment_links reports status "unreachable", orchestrator_capabilities/delegate_task/t3_* fails with "did not answer", device_list shows an offline host or missing device, or an ADB/USB/SSH/Tailscale device is not yet connected). Wait for the device to appear and run the requested task automatically instead of giving up and asking the user to retry later, unless the user explicitly asked not to wait or the link is missing/expired.
---

# wait-for-device: wait until an unavailable device comes online

When a task depends on a specific machine or device that is currently offline
or disconnected, **waiting is the default**. Do not abandon the task with "tell
me when it is back" and do not silently fall back to the local machine, another
device, or a different model.

## 1. Decide whether to wait

Run one probe first to confirm the exact state; do not spam retries in the same
turn.

| Target | Probe | Wait? |
|---|---|---|
| Linked T3 Code environment (`nixos`, VPS, remote Mac, ...) | `t3_environment_links` | Yes when `status` is `unreachable` (or a tool call failed with `did not answer` / timeout on a valid link). |
| T3 Code simulator/emulator host | `device_list` | Yes when the required host is offline/unreachable or a required device has not appeared yet. No if the simulator/emulator is already listed as shut down on an online host (`device_open` boots it). |
| Local physical or network device (ADB/USB, serial, SSH, Tailscale, mount) | One quick non-blocking check (`adb devices`, `test -e`, `mountpoint -q`, `nc -z -w 3`) | Yes when absent/offline. |

Do **not** wait when:

- The user explicitly opted out ("check if it's up", "don't wait", "run locally
  if offline", "skip if unavailable").
- Waiting cannot fix the failure:
  - A T3 environment is not listed or has status `expired` — follow T3 rules:
    call `t3_environment_link` and end the turn.
  - An *online* target returned a permanent error (permission/access denied,
    missing provider or model, invalid repo/path, revoked auth).
- You are running as a **delegated child or subagent**: do not leave a
  scheduled wait on a child thread. Report the unreachable target
  (`environmentId` / `hostId` and error) back to the parent so the top-level
  thread owns the wait.

## 2. Waiting in T3 Code (`schedule_task` available)

Never use a shell `sleep` or polling loop when `schedule_task` is available.

### Start the wait

1. Avoid duplicates: if this thread already has an active wait task for the
   same device, update it instead of creating a second one.
2. Call `schedule_task` with:
   - `bindToCurrentThread: true`
   - `title`: `"Wait for <device>"`
   - `schedule`: `{ "type": "interval", "everyMs": 60000 }` (or the user's
     requested interval, minimum `60000`)
   - `prompt`: a self-contained check-and-execute prompt containing:
     - Target identity (`environmentId` + label, `hostId` + device, or probe
       command), `startedAt` (ISO timestamp), and deadline (user-specified, or
       **48 hours** from `startedAt` by default).
     - Exact lightweight probe (`t3_environment_links` only for linked
       environments — do not call `orchestrator_capabilities` or
       `delegate_task` while `status` is `unreachable`).
     - What to do once available: **first** call
       `delete_scheduled_task(scheduledTaskId="<ID>")`, **then** run the full
       pending task (include the complete goal, target, exact requested
       provider/model/options, repo/branch, and constraints so it survives
       context compaction).
     - What to do if still unavailable (backoff table below, plus expiry and
       deadline handling).
     - Explicit instruction: never call `list_scheduled_tasks` during a
       scheduled run; use the embedded `scheduledTaskId`.
3. Immediately after creation returns `scheduledTaskId`, make one update call
   `schedule_task(scheduledTaskId="<id>", prompt="...")` with that exact
   `scheduledTaskId` filled into `prompt` (updating only `prompt` keeps
   `schedule`, `bindToCurrentThread`, and `title` intact).
4. Reply briefly to the user (in their language) with:
   - Which device is unavailable and the observed status/error.
   - That you are waiting automatically and will run the task once it appears
     (without falling back to another machine or model).
   - The next scheduled check time returned by `schedule_task`.
   - That they can reply to cancel, switch targets, or check immediately once
     they turn it on.
5. End the turn cleanly. Do not settle the thread.

If `schedule_task` itself fails, report the error clearly instead of pretending
a wait is active.

### On each scheduled check

1. Run the single lightweight probe (`t3_environment_links`, `device_list`, or
   local check). Never call `list_scheduled_tasks`.
2. Branch on the result:
   - **Device is available:**
     1. Call `delete_scheduled_task(scheduledTaskId="<ID>")` **before**
        starting the work so the task cannot fire a second time.
     2. If the task had already dispatched remote work before a mid-run
        disconnect, inspect its state (`t3_thread_read` / `task_status`) before
        deciding whether to resume or re-run.
     3. Execute the pending task as requested. If the target goes offline again
        mid-call (`did not answer`), re-schedule the wait cleanly.
   - **Link became `expired` or disappeared:** delete the scheduled task, call
     `t3_environment_link`, and tell the user.
   - **Deadline reached (user deadline or 48 hours default):** delete the
     scheduled task and inform the user that the device did not appear within
     the wait window and they can reply to resume waiting.
   - **Still unavailable:** step `everyMs` up based on elapsed time since
     `startedAt` (only call `schedule_task` when crossing into a higher tier):

     | Elapsed since `startedAt` | `everyMs` | Interval |
     |---|---|---|
     | `< 2 min` | `60000` | 1 min |
     | `2-5 min` | `120000` | 2 min |
     | `5-15 min` | `300000` | 5 min |
     | `15-45 min` | `600000` | 10 min |
     | `45-90 min` | `900000` | 15 min |
     | `> 90 min` | `1800000` | 30 min (cap) |

     Reply with one short line stating the device is still unavailable and when
     the next check runs.

### When the user replies while waiting

- **Cancel or switch targets** ("stop waiting", "cancel", "do it locally"):
  delete the scheduled task first (`delete_scheduled_task`), then follow the
  new instruction.
- **User says the device is up** ("it's on", "continue"): probe immediately.
  If online, delete the scheduled task **first**, then execute the pending
  task. If still offline (e.g., still booting), report the status and reset the
  existing task's `everyMs` to `60000` (1 min) and `startedAt` in its prompt to
  now.

## 3. Outside T3 Code (no `schedule_task` tool)

- **Native timer/wakeup tool available** (e.g., Claude Code `ScheduleWakeup`,
  Antigravity `schedule`): use it with the same stepped backoff (`1m -> 2m ->
  5m -> 10m -> 15m -> 30m`) instead of shell `sleep`.
- **Shell tools only:**
  - Prefer a dedicated blocking waiter when one exists (for example,
    `timeout 600 adb wait-for-device` for an ADB phone).
  - Otherwise run one bounded wait with backoff (`5s -> 15s -> 30s`, capped at
    ~10 min per check) probing the exact condition. If still absent when the
    window expires, report the current status and ask whether to keep waiting.
- Respect T3 Code tool boundaries: never bypass `device_*` or
  `t3_environment_*` with `simctl`, `adb`, or `ssh` wrappers when those tools
  own the device.
