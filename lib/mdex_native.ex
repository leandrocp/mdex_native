defmodule MDExNative do
  @external_resource "README.md"
  @moduledoc File.read!("README.md")

  @typedoc "Options as a `MDExNative.Options` struct, a keyword list or a map."
  @type options :: MDExNative.Options.t() | [MDExNative.Options.option()] | map()
end
