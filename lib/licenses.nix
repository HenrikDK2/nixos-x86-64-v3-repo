{ lib }:

# Whether a recipe's build may be pushed to the public Cachix cache. Fails
# closed: a package without a licence, or with any licence that does not allow
# redistribution, is not pushed.
let
  # Published by their owner although the licence is not marked
  # redistributable: Stilra is the owner's project (PolyForm Noncommercial).
  ownerApproved = [ "PolyForm-Noncommercial-1.0.0" ];

  allowed = l: (l.redistributable or (l.free or false)) || lib.elem (l.spdxId or null) ownerApproved;
  licenses = drv: lib.toList (drv.meta.license or [ ]);
  redistributable = drv: licenses drv != [ ] && lib.all allowed (licenses drv);
in
{ package, target }:
if target ? meta.license then redistributable target
else if lib.isDerivation package then redistributable package
else
  let
    members = lib.filter lib.isDerivation (lib.attrValues package);
    # Symlink farms and other local-only glue hold only references to other
    # packages, which are checked themselves.
    glue = drv: drv.preferLocalBuild or false;
  in
  members != [ ] && lib.all (drv: glue drv || redistributable drv) members
