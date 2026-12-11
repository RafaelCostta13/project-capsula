# Referências de interoperabilidade importadas

Material público sintético do Capsule Key Manager. Preservado em `tests/` para manter caminhos dos documentos e verificadores. Não substitui `spec/`, onde ficarão os testes RSpec da API. Não usar estas chaves em operação.

Na raiz, com Ruby/OpenSSL compatível:

```sh
ruby tests/interop/verify_rf002.rb
ruby tests/interop/verify_rf007.rb
ruby tests/interop/verify_rf010.rb
```

A suíte Python original não integra este pacote. Os verificadores não são serviços de produção.
