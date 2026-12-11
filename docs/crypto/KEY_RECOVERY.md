# Recuperação determinística de uma chave operacional

O serviço de recuperação coordena os módulos operacionais RF003, RF004 e RF005. O chamador fornece a MASTER original separadamente dos metadados públicos e seleciona explicitamente o ambiente e o identificador da MASTER. Todos os dados são recebidos em memória.

## Interface

Os modelos ficam em `capsule_key_manager.models.recovery`.

| Modelo | Campos e uso |
| --- | --- |
| RecoveryParameters | master_id, environment, capsule_uuid, salt, crypto_version e key_generation, todos obrigatórios. Registro imutável de metadados históricos públicos. |
| RecoveryReference | envelope, expected_identity (ObjectIdentity do RF005), expected_sha256 binário e max_envelope_size. Registro imutável com todos os campos obrigatórios, sem repr dos conteúdos. |
| RecoveryStatus | CONFIRMED ou UNCONFIRMED. |
| RecoveryResult | status, parameters e o método get_key() para obtenção explícita dos bytes recuperados. Os metadados de cápsula, versão, geração, identificação da MASTER e ambiente estão em parameters. |

A função `services.key_recovery.recover_capsule_key(master_key, parameters, *, selected_master_id, selected_environment, reference=None)` retorna RecoveryResult somente em caso de sucesso. O parâmetro reference=None expressa ausência voluntária de objeto conhecido. Fornecer uma referência parcial ou inválida interrompe a chamada.

Os modelos de entrada apenas transportam dados. O serviço valida antes de confiar neles. master_id é texto opaco não vazio. O serviço rejeita texto vazio ou somente espaços, sem normalizar identificadores. Rótulos com conteúdo são comparados exatamente. São aceitos DEV, STAGING e PROD. O identificador selecionado e o ambiente declarado precisam coincidir com os históricos antes da derivação. Esses rótulos não entram no HKDF. Sua igualdade não autentica a MASTER nem comprova independência entre os ambientes.

A geração reconhecida é o inteiro 1. O RF004 valida MASTER binária de 32 bytes, salt original de 32 bytes, UUID v4 canônico e versão inteira 1, e reproduz o OKM usando a receita histórica. Cada ambiente precisa usar MASTER independente. [Perfil de derivação](KEY_DERIVATION.md)

## Reprodução e confirmação

Com os parâmetros completos, o serviço deriva a chave uma única vez e valida sua estrutura. Sem objeto conhecido, retorna UNCONFIRMED. A mesma MASTER e os mesmos parâmetros reproduzem a mesma chave, inclusive quando a MASTER candidata está errada. Esse estado expressa apenas reprodução, sem autenticação nem autorização de cadastramento.

Com referência, o serviço valida sua completude e exige correspondência entre cápsula, versão criptográfica e geração histórica. O RF005 então confere estrutura, limite de processamento, identidade externa, AAD, SHA-256 e tag GCM. CONFIRMED somente é atribuído após sucesso integral. Falhas jamais retornam UNCONFIRMED nem uma chave parcial utilizável. [Validação criptográfica](CRYPTO_VALIDATION.md)

TypeError e ValueError distinguem tipos ou valores inválidos por mensagens fixas. Divergências de master_id, ambiente, geração e identidade têm mensagens específicas. As falhas de derivação, integridade e autenticação preservam as exceções seguras do núcleo. Erros internos criptográficos geram RuntimeError. KeyboardInterrupt e SystemExit propagam. Uma falha GCM pode resultar de chave, parâmetros, referência ou objeto incorretos e não identifica isoladamente qual entrada é responsável.

## Proteção do resultado

RecoveryResult é uma classe com slots, sem dataclass nem dicionário de atributos. repr e str exibem somente o estado. dataclasses.asdict e a serialização JSON padrão rejeitam o objeto. O resultado recusa a extração de estado por __getstate__, a cópia padrão e a serialização por pickle. get_key() entrega explicitamente a representação binária, sem criar automaticamente uma cópia hexadecimal. Quando necessária, a conversão explícita pode usar capsule_key_to_hex do RF004.

A introspecção, acesso aos slots privados ou um serializador personalizado ainda podem alcançar a chave. Essa proteção evita exposição automática comum, mas não é isolamento de memória. Python, seus objetos imutáveis, o backend, swap, dumps e diagnósticos podem reter cópias. O serviço descarta sua referência local à chave ao terminar, inclusive após falha. O resultado de sucesso permanece sensível enquanto o chamador o mantiver vivo.

## Procedimento conceitual

1. A administração identifica a cápsula e obtém da plataforma os parâmetros históricos públicos preservados.
2. O operador recebe esses parâmetros na máquina offline, escolhe a MASTER física correspondente e declara seu ambiente e master_id.
3. Se houver objeto de referência, o chamador fornece a identidade esperada e o digest de uma fonte confiável independente do envelope.
4. O serviço reproduz a chave e retorna o estado de confirmação, ou interrompe por falha.
5. O operador avalia o estado. Reprovisionamento depende dos procedimentos futuros de Capsule API e Capsule Admin. A MASTER permanece offline e nunca é transferida à plataforma.

Perder salt, UUID, receita histórica ou MASTER pode impedir recuperação. Recuperar uma chave não restaura o banco, storages ou a plataforma. A autenticação de um objeto não comprova integridade dos demais objetos ou completude dos backups.

Custódia, formato físico, transporte, cofre, rotação e comprometimento permanecem em PD-08. Nonces, limites e restauração segura seguem em PD-09. O Disaster Recovery Kit continua em PD-21. Esta entrega não homologa uso de segredos em produção.
