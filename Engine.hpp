#pragma once
struct Engine {
    enum Action { none, start, stop };
    enum Issue { ok, disappeared, launchFailed, quitFailed };
    Action pending = none;
    Issue issue = ok;
    double due = 0, timeout = 0;
    int pid = 0, quitting = 0;
    bool demand = false, paused = false;

    void fail() {
        issue = pending == start ? launchFailed : quitFailed;
        pending = none;
        timeout = due = 0;
    }
    // Each input is a fresh snapshot. Deadlines use monotonic seconds.
    Action update(double now, bool work, int target, bool pause = false,
                  bool retry = false, int delay = 3, bool ready = true,
                  bool allowStart = true, bool allowStop = true) {
        if (!allowStop) due = 0;
        bool unexpected = pid && !target && demand && work && !paused && !quitting;
        if (pending == start && pid && !target) {
            pending = none;
            timeout = 0;
        }
        if (retry || paused || work != demand || pid != target) {
            issue = ok;
            due = 0;
        }
        demand = work;
        paused = pause;
        pid = target;
        if (pending == stop && quitting != pid) {
            pending = none;
            timeout = 0;
        }
        if (quitting != pid) quitting = 0;
        if (pending == start && pid && ready) {
            pending = none;
            timeout = 0;
        }
        if (pending != none && now >= timeout) fail();
        if (pause) {
            due = 0;
            return none;
        }
        if (unexpected && !retry) issue = disappeared;
        if (pending != none || issue != ok) return none;
        if (work || !pid) due = 0;
        if (allowStart && work && !pid) {
            pending = start;
        } else if (allowStop && !work && pid) {
            if (!due) due = now + delay;
            if (now < due) return none;
            due = 0;
            quitting = pid;
            pending = stop;
        } else return none;
        timeout = now + 15;
        return pending;
    }
};
