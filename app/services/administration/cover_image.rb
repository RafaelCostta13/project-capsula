require "tmpdir"
require "timeout"

module Administration
  class CoverImage
    class Invalid < StandardError; end
    class Unavailable < StandardError; end

    MAX_UPLOAD = 5 * 1024 * 1024
    MAX_DIMENSION = 4096
    MAX_PIXELS = 16_777_216
    CONTENT_TYPE = "image/webp"
    Image = Data.define(:body, :width, :height)

    def self.upload_limit
      limit("COVER_UPLOAD_MAX_BYTES", MAX_UPLOAD)
    end

    def self.limit(variable, maximum)
      value = Integer(ENV.fetch(variable, maximum.to_s), 10, exception: false)
      raise Unavailable unless value && value.between?(1, maximum)

      value
    end

    def normalize(bytes)
      raise Invalid unless bytes.bytesize.between?(1, self.class.upload_limit)

      type = format_for(bytes)
      Dir.mktmpdir("capsule-cover-") do |dir|
        source = File.join(dir, "source")
        target = File.join(dir, "normalized.webp")
        output = File.join(dir, "dimensions")
        File.binwrite(source, bytes)
        execute(dir, "identify", "-regard-warnings", "-ping", "-format", "%w %h\n", "#{type}:#{source}", output:)
        dimensions(File.binread(output, 128))
        execute(dir, "-regard-warnings", "#{type}:#{source}", "-auto-orient", "-strip", "-colorspace", "sRGB",
          "-resize", "800x800>", "-quality", "80", "WEBP:#{target}")
        execute(dir, "identify", "-regard-warnings", "-ping", "-format", "%w %h\n", "WEBP:#{target}", output:)
        width, height = dimensions(File.binread(output, 128))
        Image.new(body: File.binread(target), width:, height:)
      end
    rescue SystemCallError
      raise Unavailable, cause: nil
    end

    private

    def format_for(bytes)
      if bytes.start_with?("\xFF\xD8\xFF".b)
        "JPEG"
      elsif bytes.start_with?("\x89PNG\r\n\x1A\n".b)
        reject_animation(bytes, 8, "acTL", little_endian: false)
        "PNG"
      elsif bytes.start_with?("RIFF") && bytes.byteslice(8, 4) == "WEBP"
        raise Invalid unless bytes.byteslice(4, 4).unpack1("V") == bytes.bytesize - 8

        reject_animation(bytes, 12, "ANIM", little_endian: true)
        "WEBP"
      else
        raise Invalid
      end
    end

    # Inspect container chunk boundaries only. ImageMagick performs image decoding and normalization.
    def reject_animation(bytes, offset, marker, little_endian:)
      while offset < bytes.bytesize
        raise Invalid if offset + 8 > bytes.bytesize

        size, kind = if little_endian
          bytes.byteslice(offset, 8).unpack("a4V").reverse
        else
          bytes.byteslice(offset, 8).unpack("Na4")
        end
        raise Invalid if kind == marker || (little_endian && kind == "ANMF")

        offset += size + (little_endian ? 8 + (size % 2) : 12)
      end
      raise Invalid unless offset == bytes.bytesize
    end

    def dimensions(output)
      match = /\A([0-9]+) ([0-9]+)\n\z/.match(output)
      raise Invalid unless match

      width, height = match.captures.map(&:to_i)
      maximum = self.class.limit("COVER_MAX_DIMENSION", MAX_DIMENSION)
      max_pixels = self.class.limit("COVER_MAX_PIXELS", MAX_PIXELS)
      raise Invalid unless width.between?(1, maximum) && height.between?(1, maximum) && width * height <= max_pixels

      [ width, height ]
    end

    def execute(dir, *arguments, output: File::NULL)
      env = { "MAGICK_CONFIGURE_PATH" => Rails.root.join("config/capsule-cover").to_s,
        "MAGICK_TEMPORARY_PATH" => dir, "PATH" => "/usr/bin:/bin" }
      pid = Process.spawn(env, "/usr/local/bin/magick", *arguments, unsetenv_others: true, chdir: dir, in: File::NULL,
        out: output, err: File::NULL, rlimit_cpu: 10, rlimit_as: 768 * 1024 * 1024, rlimit_fsize: Storage::Service::MAX_BYTES)
      _, status = Timeout.timeout(12) { Process.wait2(pid) }
      raise Invalid unless status.success?
    rescue Timeout::Error
      Process.kill("KILL", pid)
      raise Invalid
    ensure
      begin
        Process.wait(pid) if pid
      rescue Errno::ECHILD
        # wait2 already reaped the process.
      end
    end
  end
end
