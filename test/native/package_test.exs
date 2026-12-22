defmodule MDExNative.Native.PackageTest do
  use ExUnit.Case, async: true

  # When a package ships `priv`, Mix links `_build/ENV/lib/mdex_native/priv` to
  # `deps/mdex_native/priv`. Every environment then shares one NIF file, and
  # compiling one can overwrite the NIF that a BEAM in another has loaded.
  test "ships no priv directory" do
    files = Mix.Project.config()[:package][:files]

    refute Enum.any?(files, &String.starts_with?(&1, "priv"))
  end
end
