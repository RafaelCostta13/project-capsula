# Proposta v1 · MASTER e derivação

A entrada secreta é uma sequência de exatamente 32 octetos uniformes de um CSPRNG do sistema operacional, gerada em máquina confiável offline. Cada ambiente (DEV, STAGING, PROD) tem MASTER independente. Uma senha, UUID, data ou texto de 32 caracteres não atende ao requisito de geração. Na fronteira binária, rejeitar tipo incorreto e tamanho diferente de 32 antes de derivar, sem incluir o valor no erro. O comprimento permite validar estrutura, mas não atesta entropia, procedência ou identidade da chave. Os bytes previsíveis da fixture são exclusivos de testes.

A MASTER nunca segue para a API, Git, prompts, CI, logs, arquivos persistentes do aplicativo, .env ou backup online. A custódia física está em PD-08. Evitar cópias, clipboard, impressão, temporários e dumps. Swap, spool e captura de tela podem reter material. Python não garante apagar todas as cópias da memória.

| Campo permanente | Proposta para v1 |
| --- | --- |
| capsule_uuid | A API atribui UUID v4 com variante RFC 9562. Representação textual canônica minúscula com hífens. Converter para 16 octetos em ordem de rede, sem reversão dos primeiros campos como em GUID little-endian. |
| salt | A API gera 32 octetos independentes com CSPRNG ao criar a cápsula e preserva o valor original. É público. Nunca regenerar durante recuperação. |
| crypto_version | Número 1 seleciona a receita v1, codificado em um octeto 01 no info. |
| master_id | Rótulo público opaco e imutável por geração e ambiente, independente dos bytes da MASTER. A API preserva a associação ao registro da cápsula. Um operador identifica a cópia física correspondente offline. |
| key_generation | Inteiro público 1 em v1. Referência imutável ao registro da chave da cápsula. Com master_id, faz a seleção histórica descrita em VERSIONING.md. |

Na representação textual proposta para octetos, usar dois dígitos hexadecimais minúsculos por byte, sem prefixo, espaços, separadores ou padding adicional. Validar antes de decodificar. O texto UUID segue a gramática específica acima. Rejeitar UUID ausente, inválido ou de outra versão/variante, salt ausente ou de tamanho incorreto, versão desconhecida e associações de geração inexistentes. A representação em hex dos segredos na fixture não especifica backup nem exportação operacional.

**HKDF.** Usar HKDF completo com SHA-256 (Extract com salt original e IKM = 32 bytes crus da MASTER, seguido de Expand com info e L = 32). OKM inteiro é a chave AES. Não inverter salt e IKM. Não usar as letras do hexadecimal como entrada. Info ocupa exatamente 28 octetos.

| Offset | Tamanho | Bytes do info |
| --- | ---: | --- |
| 0 | 11 | Literal UTF-8 `capsule/key`, hex `63617073756c652f6b6579`, sem BOM ou terminador |
| 11 | 1 | `01` |
| 12 | 16 | UUID da cápsula em ordem de rede |

O literal reserva este domínio exclusivamente para chave operacional. O tamanho fixo dos três campos elimina a ambiguidade sem serializador JSON, delimitador ou dependência de locale. Para a cápsula fictícia `00112233-4455-4677-8899-aabbccddeeff`, o info completo é `63617073756c652f6b65790100112233445546778899aabbccddeeff`. Python pode usar UUID.bytes e HKDF. Ruby pode decodificar os pares hex do UUID validado sem hífens e usar OpenSSL::KDF.hkdf.

Nome, descrição, preço, data de abertura, participantes e dados pessoais ficam fora da derivação. O mapeamento imutável determina qual MASTER fornecer. Mudar um rótulo não cria uma nova chave nem autoriza zerar contadores.
