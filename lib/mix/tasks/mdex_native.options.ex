defmodule Mix.Tasks.MdexNative.Options do
  @shortdoc "Copies MDEx's options contract into native/options.exs"

  @moduledoc """
  Copies `priv/options.exs` from MDEx at a commit to `native/options.exs` and records the commit in `native/options.sha`:

      mix mdex_native.options 5c632a9dc249004f819467d3a04f0472c032fe8a

  With `--check`, fails when `native/options.exs` differs from MDEx's file at the commit in `native/options.sha`:

      mix mdex_native.options --check
  """

  use Mix.Task

  @compile {:no_warn_undefined, :public_key}

  @contract_path "native/options.exs"
  @sha_path "native/options.sha"
  @host "https://raw.githubusercontent.com"

  @impl Mix.Task
  @spec run([String.t()]) :: :ok
  def run(["--check"]) do
    sha = @sha_path |> File.read!() |> String.trim() |> sha!()

    if File.read!(@contract_path) == download!(sha) do
      Mix.shell().info("#{@contract_path} equals MDEx's at #{sha}")
    else
      Mix.raise(
        "#{@contract_path} differs from MDEx's at #{sha}. Change it in MDEx, then run `mix mdex_native.options <sha>`"
      )
    end
  end

  def run([sha]) do
    sha = sha!(sha)
    File.write!(@contract_path, download!(sha))
    File.write!(@sha_path, sha <> "\n")
    Mix.shell().info("Copied #{@contract_path} from MDEx at #{sha}")
  end

  def run(_args),
    do: Mix.raise("usage: mix mdex_native.options <sha> | mix mdex_native.options --check")

  @spec sha!(String.t()) :: String.t()
  defp sha!(sha) do
    if sha =~ ~r/\A[0-9a-f]{40}\z/,
      do: sha,
      else: Mix.raise("expected the full SHA of a commit of MDEx, got: #{inspect(sha)}")
  end

  @spec download!(String.t()) :: binary()
  defp download!(sha) do
    Enum.each([:inets, :ssl, :public_key], &Mix.ensure_application!/1)
    {:ok, _started} = Application.ensure_all_started(:inets)
    {:ok, _started} = Application.ensure_all_started(:ssl)

    url = ~c"#{@host}/leandrocp/mdex/#{sha}/priv/options.exs"

    ssl = [
      verify: :verify_peer,
      cacerts: :public_key.cacerts_get(),
      customize_hostname_check: [match_fun: :public_key.pkix_verify_hostname_match_fun(:https)]
    ]

    case :httpc.request(:get, {url, []}, [ssl: ssl], body_format: :binary) do
      {:ok, {{_version, 200, _reason}, _headers, body}} ->
        body

      {:ok, {{_version, status, _reason}, _headers, _body}} ->
        Mix.raise("GET #{url} returned #{status}")

      {:error, reason} ->
        Mix.raise("GET #{url} failed: #{inspect(reason)}")
    end
  end
end
