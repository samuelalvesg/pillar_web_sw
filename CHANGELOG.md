# Changelog

## 0.1.0-alpha.3

- Correção: HTML do núcleo que uma rede de borda (Cloudflare e parecidas) modifica em trânsito não rejeita mais a instalação do worker. A tabela passa a trazer `headHash`/`headSize` (hash e tamanho do documento até o primeiro `<body`) nas entradas `.html`/`.htm`; se o hash do arquivo inteiro não bate, o worker aceita a resposta quando é 200, same-origin, `text/html` e o trecho até `<body` bate, e guarda a cópia sem o link `cdn-cgi/content` e sem o script `__CF$cv$params`. Qualquer outro arquivo continua com a conferência estrita. A tabela muda (campos novos), mas o `release_id` só muda por causa do novo modelo do worker.
- `lastInstallError` agora traz a URL, o hash recebido e o esperado, e os tamanhos recebido e esperado; no caso do HTML, também o motivo da recusa.
- README: diagnóstico de "offline nunca funciona atrás de uma borda que reescreve HTML".

## Não lançado

- `canvaskit/**` passa a entrar na tabela quando existe no disco (build com `--no-web-resources-cdn`), sem hash no nome (`urlHashed: false`); a classificação por `web_sw.yaml` decide núcleo, sob demanda ou ignorado. `*.symbols` e `*.map` continuam fora.
- Gerador `dart run pillar_web_sw:generate`: varredura de `build/web`, tabela no formato do `precache_manifest.json`, conferência com o manifesto do SDK, `release_id` por conteúdo, `web_sw.yaml` e classificação núcleo / sob demanda / ignorados (`--print-table`, `--check-only`, `--release-id`).
- Gravação de `app-service-worker.js` (modelo do worker com a tabela embutida, determinístico) e `app-sw-register.js` no diretório de build; `--check-only` e `--print-table` continuam sem gravar.
- `--kill-switch`: worker que apaga os caches `<cachePrefix>-*` e se desregistra, no mesmo nome do worker.
- Testes: texto gerado em Dart e cenários do worker em Node (mocks de `caches`/`fetch`/`self`), pulados quando o Node não existe.
- Worker: a instalação busca `config.js` (`cache: 'reload'`) e o guarda em `<prefix>-runtime`, em melhor esforço (falha não rejeita a instalação; vai para `configPrefetchError` no status), para a reabertura offline ter a configuração do tenant.
- Worker: `clients.claim()` passa a depender de uma marca de primeira instalação gravada no `install` (`registration.active` nulo), não mais da ausência de outro cache de release.
- Correção: o `release_id` passa a incluir a versão do modelo do worker, e a instalação do worker baixa para `<prefix>-core-<id>-installing` e promove só no sucesso. Antes, um worker novo com o mesmo núcleo apagava o cache que o worker ativo servia e, se a instalação falhasse, o app deixava de abrir offline. Os `release_id` gerados mudam uma vez com esta versão.
