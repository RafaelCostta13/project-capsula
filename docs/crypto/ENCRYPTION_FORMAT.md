# Proposta v1 · Envelope de um objeto

Um registro binário contém um objeto completo. Plaintext é a sequência original de bytes do vídeo ou mensagem. AES-256-GCM usa a chave operacional de 32 bytes, o nonce de 12 bytes e o cabeçalho como AAD. Ciphertext tem o comprimento do plaintext. A tag de 16 bytes autentica ciphertext e AAD sob a chave e o nonce. AAD é visível. O digest SHA-256 é um metadado externo de 32 bytes.

| Offset (bytes) | Tamanho | Campo binário |
| ---: | ---: | --- |
| 0 | 1 | envelope_version = 01 |
| 1 | 1 | crypto_version = 01 |
| 2 | 4 | key_generation = 00000001, inteiro unsigned big-endian |
| 6 | 16 | UUID da cápsula |
| 22 | 16 | UUID do depósito |
| 38 | 16 | UUID permanente do objeto |
| 54 | 1 | finalidade, 01 vídeo ou 02 mensagem |
| 55 | 12 | nonce reservado |
| 67 | N | ciphertext |
| 67 + N | 16 | tag integral |

Os três UUIDs seguem o perfil v4 em ordem de rede da proposta. O cabeçalho de 55 bytes é o AAD exato, na ordem da tabela, sem separadores, comprimentos adicionais, codificação textual ou padding. Assim cada finalidade, depósito e objeto têm identidades distintas e imutáveis. O envelope tem exatamente 83 + N bytes. Sua fronteira provém do objeto de storage, um envelope por arquivo. Para tamanho total T conhecido, exigir T ≥ 83 e N = T − 83 dentro do limite de uso. Um plaintext vazio é representável. Não concatenar registros. Bytes adicionais deslocam o limite do ciphertext e invalidam a autenticação.

**Escrita.** Python AESGCM.encrypt retorna ciphertext seguido da tag. Ruby concatena a saída de Cipher#update e #final e obtém auth_tag(16) separadamente. Nos dois casos gravar cabeçalho, nonce, ciphertext e tag nessa ordem. O hash cobre **todos os bytes do envelope**, do offset zero até o último byte da tag, sem o digest, sem hex e sem o transporte. Copiar esses mesmos bytes para as réplicas.

**Leitura.** Usar tamanho limitado antes de alocar memória. Selecionar um parser conhecido e validar tipos, comprimentos, versões e geração. Reconstituir o cabeçalho esperado a partir do registro confiável do objeto solicitado e exigir igualdade byte a byte. Confiar apenas no cabeçalho recebido permitiria trocar um envelope inteiro por outro igualmente autêntico. Se houver revisões de conteúdo, cada revisão recebe identificador permanente distinto e o catálogo determina qual é a esperada.

Comparar o SHA-256 com a referência preservada separadamente no catálogo ao armazenar, comparar réplicas, transferir e restaurar. O hash detecta corrupção. Quem pode substituir objeto e digest pode recomputar o hash. Em seguida autenticar GCM com a chave histórica, o nonce recebido, o AAD esperado e a tag completa. No Python, passar ciphertext || tag a AESGCM.decrypt. No Ruby, configurar decifrador GCM, chave, IV, auth_tag e auth_data antes de update/final. Reter toda saída de update privadamente até final ter sucesso. Em erro de identidade, chave, formato, versão, digest ou tag, abortar sem liberar bytes, resíduos parciais ou diagnóstico com segredos. Não encaminhar prévias nem gravar plaintext temporário antes da autenticação.

O RF022 implementa esta estrutura em uma instância AES-GCM por objeto,
com buffers internos de 64 KiB, inclusive para o SHA-256. A saída tem
ciclo de vida delimitado pelo bloco de consumo de um arquivo privado
anônimo. O verificador incremental descarta o plaintext de `update` e
conclui a autenticação com `final`. [Integração](CAPSULE_API_INTEGRATION.md)
