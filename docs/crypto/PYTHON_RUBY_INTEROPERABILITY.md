# Interoperabilidade criptográfica Python e Ruby

O RF010 verifica o perfil v1 de desenvolvimento com dados públicos sintéticos.
Python usa as funções operacionais de derivação, leitura e autenticação.
Ruby monta os campos de forma independente e usa `OpenSSL::KDF.hkdf` e
`OpenSSL::Cipher`. A criptografia sintética em Python usa `AESGCM` dentro
dos testes. As duas linguagens usam bibliotecas da família OpenSSL.
[Contrato v1](CRYPTOGRAPHIC_CONTRACT.md) · [Decisão de desenvolvimento](../adr/ADR-001-perfil-criptografico-de-desenvolvimento.md)

| Componente | Versão verificada localmente |
| --- | --- |
| CPython | 3.12.3 |
| Cryptography e backend OpenSSL | 51.0.1 e 4.1.1 |
| Ruby, extensão OpenSSL e biblioteca carregada | 3.4.1, 3.3.0 e 3.0.13 |

## Bytes comparados

- A derivação usa a MASTER e o salt binários de 32 bytes. O HKDF-SHA256
  usa 28 bytes de contexto e um OKM de 32 bytes. O contexto é composto por
  `capsule/key`, o byte de versão e os 16 bytes do UUID da cápsula.
  Master ID, ambiente e geração ficam fora do HKDF e são usados na
  associação da chave. [Derivação v1](KEY_DERIVATION.md) · [RFC 5869](https://www.rfc-editor.org/rfc/rfc5869)
- Os UUIDs são v4 canônicos com variante RFC e ordem de rede. A representação
  das chaves usa 64 caracteres ASCII hexadecimais minúsculos e preserva
  zeros iniciais. O verificador valida a forma textual antes de converter
  para bytes. [RFC 9562](https://www.rfc-editor.org/rfc/rfc9562)
- O envelope começa com o AAD binário de 55 bytes. A geração ocupa quatro
  bytes unsigned big-endian. Depois do AAD vêm nonce de 12 bytes,
  ciphertext de tamanho variável e tag GCM integral de 16 bytes. O SHA-256
  cobre todo o envelope. A identidade e o digest esperados são fornecidos
  separadamente. [Envelope e AAD](ENCRYPTION_FORMAT.md) · [Autenticação](CRYPTO_VALIDATION.md) · [NIST SP 800-38D](https://csrc.nist.gov/pubs/sp/800/38/d/final) · [FIPS 180-4](https://csrc.nist.gov/pubs/fips/180-4/upd1/final)
- O verificador RF007 reconstrói os 81 bytes do documento físico, obtém o
  SHA-256 integral e compara os oito primeiros bytes usados como checksum.
  A suíte Python confirma o mesmo vetor mediante preparo e restauração.
  [Formato físico](MASTER_BACKUP_FORMAT.md) · [Verificador RF007](../../tests/interop/verify_rf007.rb)

## Vetores e testes cruzados

O vetor original RF002 continua sendo a fonte da chave de referência. A
fixture RF010 registra três variações de HKDF, alterando uma entrada por vez,
e seis envelopes para as duas direções. As respostas fixas foram obtidas
com Ruby/OpenSSL e comparadas com o Python, que reconstrói cada envelope a
partir de sua identidade e do conteúdo sintético. A suíte abrange vídeo
sintético e mensagem, conteúdo vazio, ASCII, UTF-8, bytes nulos, bytes
altos e múltiplos blocos. Cada vetor novo tem nonce distinto sob a chave
pública de teste. A repetição do mesmo vetor conserva todos os seus bytes
e serve apenas para reproduzir a resposta conhecida.
[Vetores RF002](../../tests/fixtures/rf002-v1.json) · [Vetores RF010](../../tests/fixtures/rf010-interop-v1.json)

Na direção Ruby para Python, a validação operacional RF005 recebe o
envelope com a identidade e o digest da fixture. Na direção Python para
Ruby, o verificador acumula internamente o resultado de `update` e só o
usa para comparar com o conteúdo sintético após o sucesso de `final`.
A resposta do processo contém apenas o estado da verificação. Os cenários
negativos cobrem associação, formatos, integridade e autenticação. Nas
mutações destinadas a testar o GCM, o digest de teste é recalculado e a
identidade independente é ajustada quando necessário para alcançar essa
etapa. [Testes cruzados e casos negativos](../../tests/interop/test_rf010_interoperability.py) · [Verificador Ruby](../../tests/interop/verify_rf010.rb)

No provisionamento sintético, Ruby gera os parâmetros públicos UTF-8 e
Python os interpreta com o RF008. Python prepara a Capsule Key com a
MASTER sintética recebida separadamente. O subprocesso Ruby recebe
somente a Capsule Key pública de teste e os parâmetros públicos e gera
um envelope. Python confirma a chave pelo RF006/RF005 com uma referência
independente. A derivação em Ruby acontece em um ensaio separado que usa
a fixture pública de HKDF. O subprocesso usa argumentos explícitos,
timeout e saída capturada. A entrada padrão usada no ensaio é um canal
de teste local para vetores públicos. [Parâmetros RF008](CAPSULE_PARAMETERS_FORMAT.md) · [Recuperação RF006](KEY_RECOVERY.md)

## Execução local

Na raiz do repositório, instale o ambiente Python conforme o README.
Para os testes cruzados, use Ruby disponível no PATH com JSON, Digest e
OpenSSL, incluindo suporte a HKDF e AES-256-GCM. Ruby é dependência de
desenvolvimento para esses testes.

```bash
.venv/bin/python -m pytest -m interop -q
.venv/bin/python -m pytest tests/interop/test_rf010_interoperability.py -q
ruby tests/interop/verify_rf002.rb
ruby tests/interop/verify_rf007.rb
ruby tests/interop/verify_rf010.rb
```

Sem Ruby, a suíte cruzada falha com uma mensagem explícita. Para a rotina
sem Ruby, use `QT_QPA_PLATFORM=offscreen .venv/bin/python -m pytest -m "not ruby_interop"`.
O workflow de interoperabilidade pode ser disparado manualmente e também
por alterações nos contratos, código relacionado, fixtures e verificadores.
[Workflow](../../.github/workflows/interop.yml) · [Resultado da entrega](../rf/RF010.md)

## Referência para a Capsule API

Use o contrato v1, a especificação do envelope e do AAD, o JSON RF008,
os vetores RF002 e RF010 e seus cenários negativos como referências
reproduzíveis. Os verificadores são código de laboratório. Na integração Rails, a API recebe somente a Capsule Key, valida sua
associação à cápsula e preserva os parâmetros históricos. A abertura
futura depende de autenticação e autorização. O cofre e o transporte
dependem de PD-08. A gestão de nonces e os limites por chave dependem de
PD-09. PD-21 permanece aberto para recuperação de desastre. Os resultados
deste RF evidenciam compatibilidade do perfil de desenvolvimento.
[Pendências do projeto](../project/PENDING_DECISIONS.md) · [Regras de acesso](../project/BUSINESS_RULES.md)

O RF022 reproduz os bytes esperados das fixtures RF002 e RF010 no codec
Rails. A jornada de DEV verifica os envelopes emitidos pelo Ruby no
Python com AESGCM, recompõe AAD e nonce independentemente e confere a
igualdade do SHA-256. O núcleo oficial do Capsule Key Manager também
autentica os dois envelopes. O verificador Ruby autentica os vetores de origem
Python. A execução normal do Rails usa Ruby/OpenSSL. [RF022](../rf/RF022.md)
