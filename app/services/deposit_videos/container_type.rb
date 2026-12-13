require "stringio"

module DepositVideos
  module ContainerType
    MP4_BRANDS = %w[isom iso2 iso3 iso4 iso5 iso6 mp41 mp42 avc1 dash M4V].map { |brand| brand.ljust(4) }.freeze
    EBML_HEADER = "\x1a\x45\xdf\xa3".b.freeze

    def self.detect(file)
      header = file.read(4096)
      return unless header

      if header.start_with?(EBML_HEADER)
        "video/webm" if webm?(header)
      elsif header.byteslice(4, 4) == "ftyp"
        iso_media_type(header)
      end
    ensure
      file.rewind
    end

    def self.iso_media_type(header)
      size = header.unpack1("N")
      return unless size.between?(16, header.bytesize) && (size % 4).zero?

      major = header.byteslice(8, 4)
      return "video/quicktime" if major == "qt  "
      "video/mp4" if MP4_BRANDS.include?(major)
    end

    def self.webm?(header)
      input = StringIO.new(header)
      input.pos = EBML_HEADER.bytesize
      size = read_vint(input, strip_marker: true, max_bytes: 8)
      return false unless size && size <= input.size - input.pos

      elements = StringIO.new(input.read(size))
      until elements.eof?
        id = read_vint(elements, strip_marker: false, max_bytes: 4)
        length = read_vint(elements, strip_marker: true, max_bytes: 8)
        return false unless id && length && length <= elements.size - elements.pos
        return elements.read(length) == "webm" if id == 0x4282

        elements.pos += length
      end
      false
    end

    def self.read_vint(input, strip_marker:, max_bytes:)
      first = input.getbyte
      return unless first && first.positive?

      size = 9 - first.bit_length
      return if size > max_bytes || size - 1 > input.size - input.pos

      value = strip_marker ? first & (0xff >> size) : first
      (size - 1).times { value = (value << 8) | input.getbyte }
      value
    end

    private_class_method :iso_media_type, :webm?, :read_vint
  end
end
