# Fundo do Casal: configuração

O app tem duas partes, e nenhuma precisa de cadastro no Google Cloud:

| Parte | Onde fica | Custo |
|---|---|---|
| App Android (APK) | Celular de cada um; versões novas no GitHub Releases | Grátis |
| Servidor (API + banco de dados) | Cloudflare Workers + D1, na sua conta Cloudflare | Grátis |

## Como se entra no app

1. Neste computador, gere um convite para cada pessoa:
   ```powershell
   .\convite.ps1 Albert
   .\convite.ps1 Ana
   ```
   Cada comando mostra um código como `K7QM-3XPA`.
2. Cada um abre o app no próprio celular, digita o seu código e toca em **Entrar**.
3. Pronto. Depois disso o app abre com a senha, a digital ou o rosto do celular.

Segurança:
- O código vale uma vez só e vence em 48 horas.
- Depois de 10 códigos errados, o endereço que tentou fica bloqueado por uma hora.
- O banco guarda só um resumo do código e da sessão, nunca o código em si.
- **Celular novo, perdido ou trocado:** gere outro convite para a mesma pessoa. Os dados continuam os mesmos.
- **Sair deste aparelho** (em Ajustes) cancela a sessão daquele celular no servidor.

## Primeira configuração do servidor (feita pelo Claude)

Usa o `wrangler`, que já está logado neste computador:

```powershell
cd api
npx wrangler d1 create fundo-do-casal        # cria o banco; o id vai no wrangler.toml
npx wrangler d1 execute fundo-do-casal --remote --file=schema.sql
npx wrangler deploy
```

## Versões novas do app

```powershell
.\publicar.ps1 "O que mudou nesta versão"
```

O script atualiza o servidor, gera o APK assinado, guarda o código no GitHub e publica a versão.
Na próxima vez que o app for aberto, aparece **"Nova versão · Atualizar agora"**.

**Importante:** a chave de assinatura fica em `app/android/fundo-do-casal.jks`, com a senha em
`app/android/key.properties`. Ela nunca vai para o GitHub. Se a chave se perder, o Android não aceita
mais atualizações por cima e o app precisa ser reinstalado. A pasta está no OneDrive, que guarda uma cópia.

## Instalar no celular (primeira vez)

1. Baixe o `FundoDoCasal-arm64.apk` da página de versões do GitHub, ou receba o arquivo pelo WhatsApp.
2. Abra o arquivo. O Android pede para permitir "instalar apps desta fonte": permita.
3. Digite o código de convite. Na primeira abertura, permita as notificações para receber o lembrete do aporte.

## Testar no computador

```powershell
cd api; npx wrangler d1 execute fundo-do-casal --local --file=schema.sql; npx wrangler dev --port 8788
cd app; flutter build web --dart-define=API_BASE=http://localhost:8788 --dart-define=DEV_LOGIN=true
.\convite.ps1 Teste -Local
```

O login de teste sem convite só funciona com o servidor local (`DEV_LOGIN=1` no arquivo `api/.dev.vars`).

Os testes automáticos não usam a internet nem mexem em banco nenhum: o do servidor cria um banco vazio na memória.

```powershell
cd api; npm test
cd app; flutter test
```
