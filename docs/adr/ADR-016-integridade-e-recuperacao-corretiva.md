# ADR-016 — Verificação progressiva e recuperação corretiva

**Escopo:** RF024 em DEV e TEST.

O RF023 fornece a referência de tamanho e SHA-256, o vínculo da revisão, as localizações exclusivas e a seleção inicial das duas cópias. O RF024 usa a seleção `redundant_verified` para delimitar acompanhamento e reparo. Quando uma nova publicação torna o envelope `superseded`, o catálogo mantém suas localizações e encerra o agendamento. A revisão original e a seleção comercial ficam fora da confirmação corretiva. O ciphertext histórico pode ser conferido após a expiração do upload de origem.

Cada réplica mantém uma próxima data de existência e de verificação integral. HEAD informa existência e acessibilidade. GET incremental fornece evidência de integridade. O resultado inconclusivo mais recente convive com a última observação conclusiva. O agendador distribui datas, limita jobs pendentes e reserva capacidade periódica em presença de incidentes. A contenção usa uma linha persistida por papel de storage.

O reparo em qualquer sentido verifica um snapshot de ciphertext, reserva um endereço de destino exclusivo e registra a localização que pretende substituir. A transação final, depois da releitura do candidato, verifica a seleção atual, a lease e o token sob lock do envelope. A chave S3 corretiva fica no subdiretório `repair`, com escrita restrita a esse caminho. O modelo preserva a identidade criptográfica, o digest esperado, a localização anterior e os candidatos incertos. A confirmação não depende de AES-GCM, reserva de nonce, custódia ou arquivo original. A futura exclusão definitiva deverá coordenar esse mesmo lock e o fencing para impedir reconstrução concorrente.

O PostgreSQL contém o estado operacional, incidentes e a última projeção agregada. A API privada usa sessão MFA e `storage.integrity.read` para expor somente a projeção. As evidências são locais de DEV/TEST e o SHA-256 depende da confiabilidade do catálogo. As decisões de infraestrutura, política de alertas e storage frio permanecem em PD-01, PD-13 e RT-048.

[Operação DEV](../operations/ENCRYPTED_INTEGRITY_DEV.md) · [ADR-015](ADR-015-preservacao-redundante-de-envelopes.md)
