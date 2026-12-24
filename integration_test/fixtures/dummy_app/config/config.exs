import Config

case System.fetch_env!("MDEX_NATIVE_E2E_CASE") do
  "default" ->
    :ok

  "force_build" ->
    config :rustler_precompiled, :force_build, mdex_native: true

  "cloudflare" ->
    config :mdex_native, artifact_source: :cloudflare

  lumis when lumis in ["lumis", "lumis_standalone"] ->
    config :mdex_native, syntax_highlighter: :lumis

  "syntect" ->
    config :mdex_native, syntax_highlighter: :syntect
end
