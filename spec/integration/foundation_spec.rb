require "socket"
require "timeout"
require "rails_helper"
require_relative "../support/queue_probe_job"

RSpec.describe "Fundação PostgreSQL e Solid Queue" do
  self.use_transactional_tests = false

  it "isola o teste, prepara tabelas técnicas e oferece UUID nativo" do
    test_db = ActiveRecord::Base.connection_db_config.database
    dev_db = ActiveRecord::Base.configurations.configs_for(env_name: "development", name: "primary").database

    expect(test_db).to eq("capsule_test")
    expect(test_db).not_to eq(dev_db)

    ActiveRecord::Base.connection_pool.with_connection do |db|
      expect(db.select_value("SELECT current_database()")).to eq(test_db)
      expect(db.select_value("SHOW server_encoding")).to eq("UTF8")
      expect(db.select_value("SHOW timezone")).to eq("UTC")
      expect(db.select_value("SELECT pg_typeof(gen_random_uuid())::text")).to eq("uuid")
      expect(db.tables).to include("schema_migrations", "ar_internal_metadata", "solid_queue_jobs",
        "solid_queue_ready_executions", "solid_queue_claimed_executions", "solid_queue_processes")
    end
  end

  it "persiste um job com o worker parado e o consome após iniciar outro processo" do
    first_worker = start_worker
    first_status = stop_worker(first_worker)
    first_worker = nil
    expect(first_status).to be_success

    job = QueueProbeJob.perform_later
    record = SolidQueue::Job.find_by!(active_job_id: job.job_id)
    expect(record.finished_at).to be_nil
    expect(SolidQueue::ReadyExecution.exists?(job_id: record.id)).to be true

    second_worker = start_worker
    Timeout.timeout(20) { sleep 0.1 until record.reload.finished_at? }

    expect(SolidQueue::ReadyExecution.exists?(job_id: record.id)).to be false
    expect(SolidQueue::FailedExecution.exists?(job_id: record.id)).to be false
    second_status = stop_worker(second_worker)
    second_worker = nil
    expect(second_status).to be_success
  ensure
    stop_worker(first_worker) if first_worker
    stop_worker(second_worker) if second_worker
    record&.destroy!
  end

  def start_worker
    pid = Process.spawn({ "SOLID_QUEUE_SKIP_RECURRING" => "true" }, "bin/rails", "runner",
      'require Rails.root.join("spec/support/queue_probe_job"); require "solid_queue/cli"; SolidQueue::Cli.start([])')
    Timeout.timeout(20) do
      supervisor = SolidQueue::Process.where(pid: pid, hostname: Socket.gethostname)
      sleep 0.1 until SolidQueue::Process.exists?(kind: "Worker", supervisor_id: supervisor.select(:id))
    end
    pid
  rescue Timeout::Error
    stop_worker(pid)
    raise
  end

  def stop_worker(pid)
    Process.kill("TERM", pid)
    Timeout.timeout(28) { Process.wait2(pid).last }
  rescue Errno::ESRCH
    Process.wait2(pid).last
  rescue Timeout::Error
    Process.kill("KILL", pid)
    Process.waitpid(pid)
    raise
  end
end
