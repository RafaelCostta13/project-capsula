require "socket"

healthy = SolidQueue::Process.where(kind: "Worker", hostname: Socket.gethostname)
  .where(last_heartbeat_at: 30.seconds.ago..).exists?
exit(healthy)
