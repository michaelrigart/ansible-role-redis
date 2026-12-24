ARG BASE
FROM ${BASE}
RUN apt-get update -qq \
  && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
    procps python3-apt python3-venv sudo systemd systemd-sysv
COPY requirements.txt /tmp/requirements.txt
RUN python3 -m venv --system-site-packages /opt/ansible \
  && /opt/ansible/bin/pip install --quiet --requirement /tmp/requirements.txt
RUN mkdir -p /etc/systemd/system/redis-server.service.d \
  && printf '[Service]\nPrivateUsers=no\n' > /etc/systemd/system/redis-server.service.d/container.conf
STOPSIGNAL SIGRTMIN+3
CMD ["/bin/sh", "-c", "mount -o remount,rw /sys/fs/cgroup && f=/proc/sys/vm/overcommit_memory && mount --bind $f $f && mount -o remount,bind,rw $f && exec /sbin/init"]
