# STGPlanner (ICRA 2025) -- skeleton-based topological exploration planner,
# ROS 1 Noetic + Gazebo 11, Jackal UGV with a simulated VLP-16 in "Scene4".
#
# Build (about 15 min, 3 parallel jobs):
#   docker build --progress=plain -t osrr/haochen-niu__stgplanner:demo .
#
# Headless demo (CPU only, software OpenGL through Xvfb for the gpu_ray lidar):
# starts Gazebo (Scene4), the robot-move stack and the STG explorer, lets it explore
# for DEMO_SECONDS of wall time and prints explored area / travelled distance and
# "[demo] RESULT: PASS|FAIL".
#   docker run --rm --cpus=3 -e NVIDIA_VISIBLE_DEVICES=void -e ROS_DOMAIN_ID=61 \
#       -e DEMO_SECONDS=1200 osrr/haochen-niu__stgplanner:demo
#
# With an NVIDIA GPU (faster lidar rendering):
#   docker run --rm --gpus all -e NVIDIA_DRIVER_CAPABILITIES=all osrr/haochen-niu__stgplanner:demo
#
# The exploration logs (time_distance_volume.txt, iteration_time.txt, trajectory.txt)
# are copied to $DEMO_OUT (default: a fresh temporary directory); mount a volume there to keep them.
FROM osrf/ros:noetic-desktop-full

ENV DEBIAN_FRONTEND=noninteractive \
    MAKEFLAGS=-j3

RUN apt-get update && apt-get install -y --no-install-recommends \
        python3-catkin-tools python3-rosdep git ca-certificates xvfb \
        libgl1-mesa-dri mesa-utils \
        ros-noetic-velodyne-gazebo-plugins ros-noetic-velodyne-description \
    && rm -rf /var/lib/apt/lists/*

# Sources first (docker/ is copied after the build so that editing the demo scripts
# does not invalidate the catkin build layer).
COPY 3rdparty /ws/src/STGPlanner/3rdparty
COPY stgp_planner /ws/src/STGPlanner/stgp_planner
WORKDIR /ws

# Dependencies declared in the package.xml files (jackal, rotors, ufomap, ...).
RUN apt-get update && (rosdep update --rosdistro noetic || true) \
    && rosdep install --from-paths src --ignore-src -r -y --rosdistro noetic \
    && rm -rf /var/lib/apt/lists/*

# Gazebo models referenced by Scene4.world (model://grey_wall, model://gazebo) are not
# shipped with the repository; fetch them from osrf/gazebo_models instead of the
# (online) Gazebo model database. They go to the system model directory because
# sim_env.launch overwrites GAZEBO_MODEL_PATH with a literal "${GAZEBO_MODEL_PATH}:...".
RUN git clone --depth 1 --filter=blob:none --no-checkout https://github.com/osrf/gazebo_models.git /tmp/gazebo_models \
    && git -C /tmp/gazebo_models sparse-checkout init --cone \
    && git -C /tmp/gazebo_models sparse-checkout set grey_wall gazebo \
    && git -C /tmp/gazebo_models checkout \
    && mkdir -p /usr/share/gazebo-11/models \
    && cp -r /tmp/gazebo_models/grey_wall /tmp/gazebo_models/gazebo /usr/share/gazebo-11/models/ \
    && rm -rf /tmp/gazebo_models

RUN . /opt/ros/noetic/setup.sh \
    && catkin init \
    && catkin config --extend /opt/ros/noetic --cmake-args -DCMAKE_BUILD_TYPE=Release \
    && catkin build -j3 -p1 --no-status --summarize

COPY . /ws/src/STGPlanner

# The nodes write their statistics to <repo>/files/exploration_data/.
RUN mkdir -p /ws/src/STGPlanner/files/exploration_data /ws/src/STGPlanner/files/vis2 \
    && useradd -m -s /bin/bash explorer \
    && chown -R explorer:explorer /ws/src/STGPlanner/files \
    && chmod +x /ws/src/STGPlanner/docker/run_demo.sh /ws/src/STGPlanner/docker/demo_monitor.py

ENV GAZEBO_MODEL_DATABASE_URI="" \
    DEMO_SECONDS=1200

USER explorer
CMD ["/ws/src/STGPlanner/docker/run_demo.sh"]
