Mix.install([
  {:mdex_native, path: Path.expand("..", __DIR__)}
])

anchor = MDExNative.anchorize("MDExNative Examples")

IO.puts("Anchor: #{anchor}")
