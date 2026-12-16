# The x86-64-v3 flags every recipe must carry. tune.nix applies them and
# lib/v3-check.nix verifies them.
{
  c = [ "-march=x86-64-v3" "-mtune=generic" ];
  rust = "-C target-cpu=x86-64-v3";
}
