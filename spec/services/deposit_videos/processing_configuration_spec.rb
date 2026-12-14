require "rails_helper"

RSpec.describe DepositVideos::ProcessingConfiguration do
  it "aplica padrões distintos para jobs e threads de mídia" do
    expect(described_class.new({})).to have_attributes(processes: 1, job_threads: 1, ffmpeg_threads: 2,
      max_file_bytes: 40_000_000, temporary_bytes: 268_435_456, attempts: 2)
  end

  it "rejeita threads inválidas e limites acima do perfil" do
    expect { described_class.new("VIDEO_PROCESSING_JOB_THREADS" => "0") }
      .to raise_error(described_class::Invalid, "VIDEO_PROCESSING_JOB_THREADS inválido")
    expect { described_class.new("VIDEO_PROCESSING_MAX_FILE_BYTES" => "40000001") }
      .to raise_error(described_class::Invalid, "VIDEO_PROCESSING_MAX_FILE_BYTES inválido")
  end
end
