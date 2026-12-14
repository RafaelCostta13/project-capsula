abort "Use a autoridade descartável de DEV/TEST" unless ApiProfile.current == "nonce_validation" && Rails.env.local?

authority = CapsuleCryptography::NonceAuthority
mode = ARGV.fetch(0)
association = JSON.parse($stdin.read)
references = association.map { |data| authority::Reference.load(data.fetch("capsule_uuid"), expected: data) }

def nonce_number(bytes)
  high, low = bytes.unpack("NQ>")
  (high << 64) | low
end

def sample(authority, reference)
  authority.open_for_validation do |client|
    nonce_number(client.reserve(reference:, purpose: "message", plaintext_bytes: 17))
  end
end

case mode
when "multiprocess"
  ActiveRecord::Base.connection_pool.disconnect!
  children = Array.new(4) do
    read, write = IO.pipe
    pid = fork do
      read.close
      counters = authority.open_for_validation do |client|
        Array.new(2500) do |index|
          purpose, bytes = index.even? ? [ "video", 40_000_000 ] : [ "message", 17 ]
          nonce_number(client.reserve(reference: references.first, purpose:, plaintext_bytes: bytes))
        end
      end
      write.write(JSON.generate(counters))
      write.close
      exit! 0
    end
    write.close
    [ pid, read ]
  end
  collected = children.flat_map do |pid, read|
    data = read.read
    read.close
    _, status = Process.wait2(pid)
    abort "Processo de validação falhou" unless status.success?

    JSON.parse(data)
  end
  abort "Contadores duplicados ou ausentes" unless collected.sort == (1..10_000).to_a
  abort "Segunda sequência ausente" unless sample(authority, references.last) == 1
  puts "RF021: 10.000 reservas em quatro processos, sem duplicidade; segunda chave inicia em 1"
when "before-commit", "lost-commit-response"
  configuration = CapsuleCryptography::NonceConnection.new("reserve")
  configuration.open do |db|
    client = authority.send(:new, db, configuration)
    failure = mode
    db.define_singleton_method(:exec) do |statement, *arguments|
      if statement == "COMMIT"
        super(statement, *arguments) if failure == "lost-commit-response"
        raise PG::ConnectionBad, "Falha sintética no caminho do commit"
      end

      super(statement, *arguments)
    end
    begin
      client.reserve(reference: references.first, purpose: "message", plaintext_bytes: 17)
      abort "O nonce foi entregue sem confirmar o commit"
    rescue authority::Unavailable
      puts "RF021: nenhum nonce entregue na simulação #{mode}"
    end
  end
when "cancel-after-commit"
  sample(authority, references.first)
  exit! 0
when "reserve-minimum"
  authority.open_for_validation do |client|
    puts nonce_number(client.reserve(reference: references.first, purpose: "message", plaintext_bytes: 1))
  end
when "reserve"
  puts sample(authority, references.first)
when "unavailable"
  begin
    sample(authority, references.first)
  rescue authority::Unavailable
    puts "RF021: reserva bloqueada"
  else
    abort "Reserva indevidamente autorizada"
  end
when "budget"
  ActiveRecord::Base.connection_pool.disconnect!
  children = Array.new(2) do
    fork do
      sample(authority, references.last)
      exit! 0
    rescue authority::BudgetExceeded
      exit! 10
    end
  end
  codes = children.map { |pid| Process.wait2(pid).last.exitstatus }
  abort "Extrapolação concorrente de orçamento" unless codes.sort == [ 0, 10 ]
  puts "RF021: uma reserva aceita e uma recusada no limite concorrente"
else
  abort "Cenário não reconhecido"
end
