// Paramètres de votre projet Supabase
// (Supabase › Project Settings › API Keys, et Project Settings › Data API pour l'URL)
//
// Quand l'application est ouverte sur votre ordinateur (adresse 127.0.0.1 ou localhost),
// elle utilise automatiquement la base de TEST locale ; sinon, la vraie base en ligne.
// La clé locale est celle qu'affiche la commande « supabase status » (ligne Publishable key).
const ENV_LOCAL = ['127.0.0.1', 'localhost'].includes(location.hostname);

window.CONFIG = ENV_LOCAL ? {
  SUPABASE_URL: "http://127.0.0.1:54321",
  SUPABASE_KEY: "sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH",
  LOCAL: true
} : {
  SUPABASE_URL: "https://ssmtfsnqbznjedgrmama.supabase.co",
  SUPABASE_KEY: "sb_publishable_vRkc0OwQfe_kUw7uuPTPsw_HDq39-mQ"   // clé « publishable » (sb_publishable_…) ou « anon »
};
