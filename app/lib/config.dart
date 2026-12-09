// Configuração do app. Os valores podem ser trocados na hora do build com
// --dart-define=NOME=valor (o publicar.ps1 já faz isso).

/// Endereço da API (Cloudflare Worker).
const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'https://fundo-do-casal.noticias-mercado.workers.dev');

/// Login de teste sem convite: só para o computador (a API também precisa estar em modo teste).
const devLogin = bool.fromEnvironment('DEV_LOGIN', defaultValue: false);

/// Repositório do GitHub onde as versões do APK são publicadas (dono/nome).
const updateRepo = 'AlbertBidjeke/fundo-do-casal';

/// Minutos sem uso até pedir a senha do celular de novo.
const lockAfterMinutes = 5;
