# Parâmetros públicos da cápsula · perfil de desenvolvimento v1

O importador `adapters.capsule_parameters_json.parse_capsule_parameters_json`
recebe bytes em memória e retorna `RecoveryParameters`. O documento é um único
objeto JSON UTF-8 sem BOM, limitado a 4096 bytes antes da decodificação. Um
futuro leitor de arquivos deve aplicar o limite antes da leitura integral.

| Campo obrigatório | Regra |
| --- | --- |
| format_version | Inteiro 1. Identifica o formato de importação, independentemente das versões criptográficas e comerciais. |
| environment | Texto exatamente DEV, STAGING ou PROD. |
| master_id | Texto opaco, não vazio nem composto apenas por brancos. Até 256 bytes UTF-8. Rejeita caracteres de controle Unicode da categoria Cc e substitutos que não representam escalares Unicode. Preserva o texto, inclusive espaços em rótulos válidos. |
| capsule_uuid | UUID v4 da variante RFC em representação textual canônica minúscula com hífens. |
| salt | Texto compatível com `[0-9a-f]{64}` por inteiro. Decodifica para 32 bytes, preservando zeros iniciais. |
| crypto_version | Inteiro 1. |
| key_generation | Inteiro 1. |

A ordem dos sete campos é livre. O leitor rejeita campos faltantes ou extras,
nomes duplicados mesmo quando escritos com escapes, valores com tipos
incompatíveis, booleanos em campos inteiros, constantes NaN e Infinity e
documentos concatenados. Campos extras incluem qualquer introdução de
material secreto. Os erros usam mensagens fixas sem reproduzir os dados
recebidos. [Exemplo público sintético](../../tests/fixtures/rf008-parameters-v1.json)

A validação estabelece conformidade estrutural. A origem, a integridade e a
correspondência com a cápsula da plataforma dependem de conferência
administrativa. O formato do salt, por exemplo, não atesta sua origem.
O limite de master_id vale para o perfil RF008. O serviço RF006 mantém
compatibilidade com rótulos históricos opacos.

Futuramente a Capsule API poderá produzir este perfil após aprovação da
integração. Leitores devem selecionar explicitamente a versão e rejeitar
versões desconhecidas. O registro histórico precisa preservar UUID, salt,
ambiente, master_id, versão e geração. A importação usa esses dados para
selecionar os parâmetros da derivação existente. [Contrato HKDF](KEY_DERIVATION.md)
