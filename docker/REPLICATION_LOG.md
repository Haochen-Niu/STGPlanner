---
venue: ICRA
year: 2025
repo: Haochen-Niu__STGPlanner
url: https://github.com/Haochen-Niu/STGPlanner
commit: 59b4145
paper: A Skeleton-Based Topological Planner for Exploration in Complex Unknown Environments
languages: C++ (ROS 1 catkin), Python
ros: ROS 1 Noetic
upstream_docker: none
replication_files: Dockerfile, docker/demo.launch, docker/run_demo.sh, docker/demo_monitor.py
base_image: osrf/ros:noetic-desktop-full
gpu_required: "no"
data: "synthetic (bundled Gazebo world Scene4; grey_wall and gazebo models fetched from osrf/gazebo_models, < 10 MB)"
demo: "Headless Gazebo 11 Scene4: Jackal + VLP-16 (gpu_ray via Xvfb/llvmpipe), robot_move stack and the STG explorer run until 95 % of map_area is explored or DEMO_SECONDS (default 1200) pass; prints explored area, path length, planning iterations and [demo] RESULT"
run_command: docker build -t osrr/haochen-niu__stgplanner:demo . && docker run --rm --cpus=3 -e NVIDIA_VISIBLE_DEVICES=void osrr/haochen-niu__stgplanner:demo
result: success
result_detail: "Scene4 full exploration on 3 CPUs (no GPU): stopped at 95.0 % of map_area (7401.8 m^2) after 771.0 s sim time (949.7 s wall, real-time factor about 0.81), path 1199.6 m, 1.56 m/s, 7925 planner iterations at 7 ms mean; paper Table I STGP Scene4 779.8 +- 17.2 s, 1194.0 +- 12.9 m, 1.53 m/s, 0.015 s; [demo] RESULT: PASS. One run, not five."
fixes: "headless launch without RViz and realTimePlot.py (docker/demo.launch); Xvfb + Mesa llvmpipe for the gpu_ray VLP-16 on CPU; grey_wall/gazebo models fetched from osrf/gazebo_models into /usr/share/gazebo-11/models because sim_env.launch overwrites GAZEBO_MODEL_PATH with a literal ${GAZEBO_MODEL_PATH}; ros-noetic-velodyne-gazebo-plugins added (not declared); rosdep -r skips unresolvable tf_ros key; files/exploration_data created and owned by the non-root user"
image_size: 4.9 GB
build_minutes: 9
work_minutes: 110
date: "2026-12-17"
---

## Summary

Success. STGPlanner is the ROS 1 Noetic code of the ICRA 2025 paper. A Jackal UGV with a VLP-16 explores
an unknown Gazebo world. The planner extracts a skeleton-based topological graph from the map and
plans viewpoint coverage tours on it. The Docker image builds all 29 catkin packages. A headless
demo runs the three upstream launch files (simulation, explorer, robot movement) in one container on
3 CPU cores without a GPU. The Scene4 run explored 95 % of the configured map area, which is the
upstream stop criterion, in 771 s of simulated time over 1199.6 m. Table I of the paper reports
779.8 +- 17.2 s and 1194.0 +- 12.9 m for STGP on Scene4. The run took 950 s of wall time because
Gazebo ran at about 0.81x real time on 3 CPUs.

## Repository

- `stgp_planner/planner`: the method (`topo_planner_node`): UFOMap, 2D grid map, skeleton and
  global topology manager, viewpoint manager, rapid and hierarchical graph cover planners, 2-opt TSP.
- `stgp_planner/exploration_manager`: `explorer_node`, launch files, `worlds/Scene4.world`
  (the only world shipped; only `topo_planner_Scene4.yaml` parameters are shipped).
- `stgp_planner/robot_move`: path execution, traversability analysis, CMU local planner and terrain analysis.
- `stgp_planner/visualization_tools`: `exploration_data` node. It logs time, distance and explored
  area to `files/exploration_data/` and stops exploration at 95 % of `map_area` (7790 m^2 for
  Scene4) or at `max_time`.
- `3rdparty/`: vendored jackal (VLP-16 as `gpu_ray`), ufomap, rotors (odometry plugin), rosserial, nmea_msgs.
- No Dockerfile and no tests upstream. The README targets Ubuntu 20.04 / Noetic with `catkin build`.

## Steps

1. Read the README, the launch files and the package manifests. The README runs three launch
   files: `sim_env.launch world:=Scene4`, `explorer.launch world:=Scene4` and `robot_move.launch`.
   `planner.launch`, which `explorer.launch` includes, always starts RViz. `visualization_tools.launch`
   starts a matplotlib plotter. Both need a display, so `docker/demo.launch` puts the three launch files
   together without them and passes `max_time` to `exploration_data`.
2. The robot's VLP-16 is a `gpu_ray` sensor (`jackal.urdf.xacro`, `gpu="true"`), and the world file
   also contains a saved `jackal` model with a `gpu_ray` sensor. A gpu_ray sensor needs an OpenGL
   context, so `run_demo.sh` starts Xvfb and, without `/dev/nvidia0`, sets `LIBGL_ALWAYS_SOFTWARE=1`
   (Mesa llvmpipe). Lidar rendering worked on the CPU.
3. `Scene4.world` uses `model://grey_wall` (materials) and `model://gazebo` (mesh used for both
   collision and visual). Neither is in the repo. Both are fetched with a sparse clone of
   osrf/gazebo_models. `sim_env.launch` sets `GAZEBO_MODEL_PATH` to the literal string
   `${GAZEBO_MODEL_PATH}:...` because roslaunch does not expand `${}`, so the models are copied
   to `/usr/share/gazebo-11/models`. The gzserver wrapper adds that directory.
4. First build: `git clone --sparse` failed on focal's git 2.25 (`fatal: cannot change to
   'https://github.com/osrf/gazebo_models.git'`). Fixed with `--no-checkout` plus `git sparse-checkout init/set`.
   rosdep: `sensor_conversion: Cannot locate rosdep definition for [tf_ros]`. This is a bogus key, and
   `-r` continues past it. `ros-noetic-velodyne-gazebo-plugins` (`libgazebo_ros_velodyne_gpu_laser.so`)
   is not declared upstream, so it is installed explicitly. `catkin build -j3 -p1`: "All 29 packages
   succeeded" (about 7 min of compile; warnings only, in ufomap).
5. First run failed because the bind-mounted output directory belonged to root and the non-root
   user could not write `roslaunch.log`. `run_demo.sh` now checks that `DEMO_OUT` is writable, and
   the monitor stops early if roslaunch exits. The Dockerfile was then reordered so that sources are
   copied before the catkin build and `docker/` after it.
6. A 240 s test run explored 2189 m^2 over 303 m and printed PASS. It showed two upstream messages
   that occur in every run: `SpawnModel: Failure - model name jackal already exist` (the world
   already contains the Jackal, and that robot is the one that runs) and `No p gain specified for pid`.
7. Full default run (`DEMO_SECONDS=1200`, `--cpus=3`, CPU only) to the 95 % stop criterion (below).
8. Rebuilt with `git -C` instead of `cd` in the model-fetch layer (Hadolint DL3003) and ran a short
   verification run (`DEMO_SECONDS=180`): 2061.6 m^2, 237.8 m, 1586 iterations, `[demo] RESULT: PASS`.

All containers were run with `--cpus=3`, `-e NVIDIA_VISIBLE_DEVICES=void` and
`-e ROS_DOMAIN_ID=61`. ROS 1 ignores `ROS_DOMAIN_ID`; each container has its own roscore on its own
network namespace. The build used `MAKEFLAGS=-j3` and `catkin build -j3 -p1`.

## Result

```
[demo] no NVIDIA device: software OpenGL (llvmpipe) for the gpu_ray lidar
[demo] launching Gazebo Scene4 + robot_move + STG explorer (budget 1200s wall time)
[demo] t=    21s  explored=  ...
[demo] t=   472s  explored= 4015.0 m^2  travelled= 595.8 m
[demo] t=   712s  explored= 5553.3 m^2  travelled= 896.8 m
[demo] t=   924s  explored= 7097.6 m^2  travelled=1162.4 m
[demo] exploration finished
[WARN] [1797532720.268541609, 16004.485000000]: ** the exploration process has finished **
[WARN] [1797532720.268573309, 16004.485000000]: total_time is 949.662110 s
[demo] exploration time 949.7 s, travelled 1199.6 m, explored area 7401.8 m^2 (95.0% of map_area 7790)
[demo] planning iterations 7925, mean iteration time 0.007 s
[demo] RESULT: PASS
```

The roslaunch log shows `max volume threshold is reach...`. Exploration started at sim time
15233.5 s ("init motion has finished") and ended at 16004.5 s, which gives 771.0 s of simulated time.

| Scene4, STGP | exploration time (s) | path length (m) | speed (m/s) | run time (s) |
|---|---|---|---|---|
| paper Table I (5 runs) | 779.8 +- 17.2 | 1194.0 +- 12.9 | 1.53 | 0.015 |
| this replication (1 run) | 771.0 sim / 949.7 wall | 1199.6 | 1.56 (sim) | 0.007 |

The sim-time and path-length results fall within the paper's standard deviation. The "run time"
here is the mean of `iteration_time.txt` from the planner node. The paper may average it differently,
and the hardware is different.

## How to reproduce

```
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/Haochen-Niu__STGPlanner.git
cd Haochen-Niu__STGPlanner
docker build --progress=plain -t osrr/haochen-niu__stgplanner:demo .
mkdir -p <out> && chmod 777 <out>
docker run --rm --cpus=3 -e NVIDIA_VISIBLE_DEVICES=void -v <out>:/out -e DEMO_OUT=/out \
    osrr/haochen-niu__stgplanner:demo
# shorter smoke run: add -e DEMO_SECONDS=240 (PASS needs >= 200 m^2 and >= 20 m)
# with an NVIDIA GPU: --gpus all -e NVIDIA_DRIVER_CAPABILITIES=all
```

`<out>` receives `time_distance_volume.txt`, `iteration_time.txt`, `trajectory.txt`, the planner's
timing files, `roslaunch.log` and the ROS logs.

## Limitations / notes

- One run, not the paper's five. Only Scene4 is in the repository; Scenes 1-3 and their parameter
  files are not released. The baselines (GBP2, TARE, FAEL) were not run.
- CPU only (no GPU was used for this run), with software rendering of the gpu_ray lidar. Gazebo
  ran at about 0.81x real time, so the exploration_data "time" (wall clock) is 950 s. The comparable
  number is the simulated time, 771 s. On a machine with a GPU or more cores, the wall time should
  approach the sim time. The GPU path (`--gpus all`) is documented but was not run.
- The upstream launch tries to spawn a second Jackal, which fails because the world file already
  contains one. Upstream runs the same way.
- `exploration_data` measures time with the wall clock (`std::chrono`), not ROS time, so its
  `max_time` and reported times are wall seconds.

## Reviewer note (2026-12-17)

Checked against the output directory of the full run:
- time_distance_volume.txt ends at 949.662 s wall, 1199.64 m and 7401.76 m^2, matching the reported figures.
- The 771.0 s of sim time is confirmed by the ROS sim timestamps: "init motion has finished" at 15233.5 s and "exploration process has finished" at 16004.485 s.
- iteration_time.txt gives a mean of 0.00725 s over 7923 iterations.
- Scene4.world references model://grey_wall (136 times) and model://gazebo (6 times), but neither is in the repo's models/ folder (only trees and scenario1.dae are), so fetching them from osrf/gazebo_models is necessary.
- sim_env.launch:7 sets GAZEBO_MODEL_PATH to the literal value "${GAZEBO_MODEL_PATH}:..."; roslaunch does not expand that, as the agent said.

The result stays success: the paper's Table I numbers for Scene4 were compared, and time and path length are within about 1 sd. Caveats: there was one run, Scene4 is the only scene released, and the baselines were not run.
