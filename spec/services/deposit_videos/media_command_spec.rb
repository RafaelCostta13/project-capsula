require "rails_helper"

RSpec.describe DepositVideos::MediaCommand do
  it "executa o comando com ambiente reduzido e limites de memória e arquivo" do
    configuration = DepositVideos::ProcessingConfiguration.new("VIDEO_PROCESSING_MEMORY_LIMIT" => "134217728")
    command = described_class.new(configuration)
    script = 'require "json"; puts JSON.generate([ENV.keys, Process.getrlimit(:AS), Process.getrlimit(:FSIZE)])'
    status, stdout, stderr = command.call(RbConfig.ruby, [ "-e", script ], input: File::NULL, rlimit_fsize: 8192)
    expect(status).to be_success
    expect(stderr).to be_empty
    expect(JSON.parse(stdout)).to eq([ [ "LANG" ], [ 134_217_728, 134_217_728 ], [ 8192, 8192 ] ])
  end

  it "limita a saída combinada e interrompe subprocessos além do timeout" do
    configuration = DepositVideos::ProcessingConfiguration.new("VIDEO_PROCESSING_OUTPUT_LIMIT" => "1024",
      "VIDEO_PROCESSING_TIMEOUT" => "1")
    command = described_class.new(configuration)
    expect do
      command.call(RbConfig.ruby, [ "-e", '$stdout.write("x" * 800); $stderr.write("x" * 800)' ], input: File::NULL)
    end.to raise_error(described_class::OutputLimit)
    expect do
      command.call(RbConfig.ruby, [ "-e", "$stdout.close; $stderr.close; sleep(30)" ], input: File::NULL)
    end.to raise_error(described_class::Timeout)
  end
end
