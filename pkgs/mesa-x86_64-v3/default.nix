{ mesa, tune, recipeName }:

{
  package = tune {
    c = true;
    rust = true;
    optLevel = 3;
    extraCFlags = [ "-fno-semantic-interposition" "-fno-plt" ];
  } (mesa.overrideAttrs (old: {
    pname = recipeName;
    mesonBuildType = "release";
    mesonFlags = (old.mesonFlags or []) ++ [ "-Db_ndebug=true" ];
  }));
}
