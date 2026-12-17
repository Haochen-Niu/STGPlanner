#!/usr/bin/env python3
"""Wait for the STGPlanner exploration to finish and summarise its statistics.

Live mode: subscribe to /exploration_data_finish and print progress from
time_distance_volume.txt (written by visualization_tools/exploration_data)
until the exploration finishes or --timeout seconds pass.
Summary mode (--summary): read the text logs and print the result line.
"""
import argparse
import os
import sys
import time

MIN_AREA = float(os.environ.get("DEMO_MIN_AREA", "200"))
MIN_DIST = float(os.environ.get("DEMO_MIN_DIST", "20"))
MAP_AREA = 7790.0  # map_area of Scene4 (planner/resource/topo_planner_Scene4.yaml)


def read_rows(path):
    rows = []
    try:
        with open(path) as handle:
            next(handle, None)
            for line in handle:
                parts = line.split()
                if len(parts) >= 3:
                    rows.append([float(x) for x in parts])
    except (OSError, ValueError):
        pass
    return rows


def last_row(data_dir):
    rows = read_rows(os.path.join(data_dir, "time_distance_volume.txt"))
    return rows[-1] if rows else None


def alive(pid):
    if pid is None:
        return True
    try:
        os.kill(pid, 0)
    except OSError:
        return False
    return True


def live(data_dir, timeout, pid=None):
    import rospy
    from std_msgs.msg import Bool

    finished = {"flag": False}

    def on_finish(msg):
        if msg.data:
            finished["flag"] = True

    rospy.init_node("demo_monitor", anonymous=True, disable_signals=True)
    rospy.Subscriber("/exploration_data_finish", Bool, on_finish)
    start = time.time()
    last_print = 0.0
    while time.time() - start < timeout and not finished["flag"]:
        time.sleep(1.0)
        if not alive(pid):
            print("[demo] roslaunch exited early", flush=True)
            break
        if time.time() - last_print >= 30.0:
            last_print = time.time()
            row = last_row(data_dir)
            if row:
                print("[demo] t=%6.0fs  explored=%7.1f m^2  travelled=%6.1f m"
                      % (row[0], row[2], row[1]), flush=True)
            else:
                print("[demo] wall %4.0fs: waiting for exploration to start"
                      % (time.time() - start), flush=True)
    print("[demo] exploration %s" % ("finished" if finished["flag"] else "timed out"), flush=True)
    return 0


def summary(data_dir):
    row = last_row(data_dir)
    iters = read_rows(os.path.join(data_dir, "iteration_time.txt"))
    if row is None:
        print("[demo] no exploration data recorded")
        print("[demo] RESULT: FAIL")
        return 1
    t, dist, area = row[0], row[1], row[2]
    mean_iter = iters[-1][3] if iters else float("nan")
    print("[demo] exploration time %.1f s, travelled %.1f m, explored area %.1f m^2 (%.1f%% of map_area %.0f)"
          % (t, dist, area, 100.0 * area / MAP_AREA, MAP_AREA))
    print("[demo] planning iterations %d, mean iteration time %.3f s" % (len(iters), mean_iter))
    ok = area >= MIN_AREA and dist >= MIN_DIST and len(iters) > 0
    print("[demo] RESULT: %s" % ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", required=True)
    parser.add_argument("--timeout", type=float, default=840.0)
    parser.add_argument("--pid", type=int, default=None)
    parser.add_argument("--summary", action="store_true")
    args = parser.parse_args()
    if args.summary:
        return summary(args.data)
    return live(args.data, args.timeout, args.pid)


if __name__ == "__main__":
    sys.exit(main())
