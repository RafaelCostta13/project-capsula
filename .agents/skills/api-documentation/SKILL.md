---
name: api-documentation
description: Mantém o contrato OpenAPI da Capsule API quando rotas, controllers, autenticação, autorização, payloads, status HTTP ou comportamento de endpoints forem criados ou alterados.
---
# Documentação de endpoints

## Entradas
Leia o RF, rotas efetivas (`config/routes.rb` e arquivos relacionados), controllers, validações, serializadores, políticas e request specs afetados. Consulte regras de negócio e segurança pertinentes.

## Procedimento
1. Identifique método, path, versão, finalidade e fronteira pública ou privada de cada endpoint.
2. Documente parâmetros, tipos, obrigatoriedade, limites realmente implementados, headers, content types, schemas e exemplos sintéticos.
3. Registre respostas e erros efetivamente implementados, status HTTP, autenticação, titularidade, permissões, idempotência e paginação quando aplicáveis. Não declare controles futuros como existentes.
4. Mantenha `docs/api/openapi.yaml` consistente com rotas e testes; reutilize componentes sem duplicação desnecessária. Contratos privados devem ficar identificados e não ser publicados com a documentação pública; separar specs quando necessário.
5. Valide o OpenAPI com ferramenta compatível configurada no projeto; compare com request specs e execute testes pertinentes. Se o validador estiver indisponível, registre a limitação, sem declarar aprovação.
6. Evite alterações incompatíveis silenciosas; reporte impactos nos consumidores e decisões de versionamento.

## Saídas
- `docs/api/openapi.yaml`: contrato inicial e endpoints implementados.
- `docs/api/README.md`: índice, instruções de validação e regras de publicação, quando necessário.
- Relatório RF com endpoints alterados, validações e pendências.

## Critério de conclusão
Contrato consistente com comportamento real, sem exemplos privados ou segredos, sem rotas administrativas expostas pelo processo público. Documentação não substitui autorização no servidor.
