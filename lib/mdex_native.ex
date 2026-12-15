defmodule MDExNative do
  @external_resource "README.md"
  @moduledoc File.read!("README.md")

  @typedoc "What every MDExNative.Comrak function takes: the `MDExNative.Options` struct, used as it is, or a keyword list or a map, checked on each call."
  @type options :: MDExNative.Options.t() | [MDExNative.Options.option()] | map()
end
