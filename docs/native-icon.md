# Native app icon

Resources/AppIcon.icon is an editable Icon Composer document. The five foreground
layers preserve the approved cat, terminal cutouts, four dots and original layout.
The shared group uses Icon Composer's Liquid Glass effects with a neutral shadow
at 0.22 opacity and translucency set to 0.16.

The Ice Porcelain design uses a white-to-pale-blue background and a blue cat
in Default. Dark uses a navy background with lighter blue foreground layers.
The cat and dots have separate sRGB gradients for each appearance.
Mono remains a system-rendered appearance.

build.sh requires Xcode 26 or later for actool and compiles the document to
Assets.car and the corresponding AppIcon.icns. Both shipping icon resources must
come from the same compiler output; the source AppIcon.icns is not copied over the
compiled fallback. The sidebar has its own cat and wordmark artwork.
BuddyMark.png independently preserves the canonical flat artwork used in usage
sharing. The compiler and Icon Composer are build tools
and are not included in the application.

Reference: https://developer.apple.com/icon-composer/
