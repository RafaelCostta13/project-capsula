# Proposta v1 · Vetores públicos de laboratório

A [fixture JSON](../../tests/fixtures/rf002-v1.json) é a tabela completa de entradas e respostas esperadas. Cada registro tem id e versão. Os campos de octetos usam hex minúsculo, dois caracteres por byte. String hex vazia significa zero bytes. Versões, comprimentos, geração e tipo são inteiros JSON. Campos terminados em _uuid são texto canônico. O contexto é texto UTF-8. O JSON organiza o teste e seus caracteres não entram no hash nem no AAD.

| Registro | Entradas | Saídas e referência |
| --- | --- | --- |
| rfc5869-A1 | IKM, salt, info e length | OKM de 42 bytes da [RFC 5869, A.1](https://www.rfc-editor.org/rfc/rfc5869#appendix-A.1). O comprimento difere intencionalmente do perfil do projeto. |
| gcm256-zero-block | Chave pública de 32 bytes zero, nonce de 12 bytes zero, AAD vazio e plaintext de 16 bytes zero | Ciphertext e tag de 16 bytes cada. Respostas fixas conferidas por AESGCM e Ruby/OpenSSL. |
| sha256-abc | Bytes 616263 | Digest conhecido de SHA-256 para a mensagem ASCII abc, conferido por hashlib e OpenSSL. |
| capsula-v1 | MASTER sintética 00…1f, salt 20…3f, contexto, versões, geração, UUIDs, finalidade mensagem, nonce e plaintext completos no JSON | uuid_hex, context_hex, info, okm, aad, ciphertext, tag, envelope e sha256. Construções independentes em Python e Ruby. |

O exemplo de projeto ocupa 91 bytes (55 de AAD, 12 de nonce, 8 de ciphertext e 16 de tag). O nonce constante e a MASTER sequencial são entradas públicas fixas para reprodução. Os resultados do projeto foram calculados com Cryptography e confrontados com uma montagem separada em Ruby. Os bindings podem usar a mesma família de primitivas OpenSSL. O vetor publicado de HKDF oferece ainda uma referência externa aos dois verificadores.

Na raiz do projeto, executar com a .venv instalada e Ruby com OpenSSL::KDF disponível.

```bash
.venv/bin/python -m pytest tests/interop
ruby tests/interop/verify_rf002.rb
```

O teste Python deriva a chave, confere o cabeçalho contra as identidades esperadas, separa o envelope por offsets, confere o digest e autentica até o plaintext. Também exige InvalidTag ao alterar separadamente chave, nonce, AAD, ciphertext ou tag. O verificador Ruby constrói e cifra a partir dos campos de entrada e compara os bytes com a mesma fixture. Ambos são exclusivos de tests, sem interface de operação com segredos.

O RF010 acrescenta variações públicas de derivação e envelopes para testes
cruzados. [Fixture RF010](../../tests/fixtures/rf010-interop-v1.json) · [Guia de interoperabilidade](PYTHON_RUBY_INTEROPERABILITY.md)
