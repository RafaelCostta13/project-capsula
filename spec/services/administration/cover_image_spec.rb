require "rails_helper"
require "zlib"
require "open3"

RSpec.describe Administration::CoverImage do
  def png_chunk(name, content)
    [ content.bytesize ].pack("N") + name + content + [ Zlib.crc32(name + content) ].pack("N")
  end

  def png(width: 1, height: 1, animation: false)
    header = [ width, height, 8, 2, 0, 0, 0 ].pack("NNCCCCC")
    "\x89PNG\r\n\x1A\n".b + png_chunk("IHDR", header) +
      (animation ? png_chunk("acTL", [ 2, 0 ].pack("NN")) : "".b) +
      png_chunk("tEXt", "Comment\0dado-sintetico") + png_chunk("IDAT", Zlib.deflate("\0\xFF\0\0".b)) + png_chunk("IEND", "")
  end

  it "decodifica PNG e devolve WebP estático sem o comentário original" do
    image = described_class.new.normalize(png)
    expect(image).to have_attributes(width: 1, height: 1)
    expect(image.body.byteslice(8, 4)).to eq("WEBP")
    expect(image.body).not_to include("dado-sintetico")
    expect(described_class.new.normalize(image.body)).to have_attributes(width: 1, height: 1)
  end

  it "normaliza JPEG estático e calcula suas dimensões" do
    jpeg, status = Open3.capture2("/usr/local/bin/magick", "-size", "3x2", "xc:red", "JPEG:-", binmode: true)
    expect(status).to be_success
    expect(described_class.new.normalize(jpeg)).to have_attributes(width: 3, height: 2)
  end

  it "limita a saída a 800 pixels no lado maior e preserva a proporção" do
    jpeg, status = Open3.capture2("/usr/local/bin/magick", "-size", "1600x1000", "xc:red", "JPEG:-", binmode: true)
    expect(status).to be_success
    expect(described_class.new.normalize(jpeg)).to have_attributes(width: 800, height: 500)
  end

  it "rejeita SVG, APNG, corrupção, dimensões excessivas e excesso de bytes" do
    animation_chunk = "WEBPANIM" + [ 0 ].pack("V")
    animated_webp = "RIFF" + [ animation_chunk.bytesize ].pack("V") + animation_chunk
    candidates = [ "<svg/>", png(animation: true), animated_webp, png.byteslice(0...-5),
      png(width: 4097), "x" * (described_class::MAX_UPLOAD + 1) ]
    candidates.each do |bytes|
      expect { described_class.new.normalize(bytes) }.to raise_error(described_class::Invalid)
    end
  end
end
