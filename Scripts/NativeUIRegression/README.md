# Original native interaction regressions

This focused iOS host compiles the original HanlinRichUI, HanlinPresentationKit,
HanlinLocalization, and HanlinPlatformContracts sources. Four original ChatUI
files form a test-only controls module; it is not another product SDK or renderer.
The host uses the existing native components and supplied data. It does not
replace the original parser, WebKit, full-chat or physical-device acceptance.

Generate into an isolated directory outside the checkout, then select a simulator
whose lease you own:

    python3 Scripts/NativeUIRegression/generate.py --build-directory /absolute/isolated/build
    xcodebuild test -project /absolute/isolated/build/HanlinInteractionRegression.xcodeproj -scheme HanlinInteractionRegression -destination 'platform=iOS Simulator,id=ALLOCATED_UDID' -jobs 2 -parallel-testing-enabled NO -derivedDataPath /absolute/isolated/DerivedData -resultBundlePath /absolute/isolated/NativeInteraction.xcresult

Cases verify original chart tap and horizontal drag selection, vertical transcript
scroll beginning inside the plot in LTR and RTL, 44-point photo selectors with
stable accessibility identifiers, native image inspection/zoom/dismissal, and the
original inference control's real host binding with an explicit accent, and
two native Quick Look open/dismiss cycles with rendered document text and
retention of the original file.

The chart fixture includes substantial content before the chart so the vertical
scroll assertion cannot be satisfied or blocked by the transcript's leading
edge. It preserves the 80-point minimum movement assertion. Photos reuse the
existing NASA assets with their correct original Earth/Mars/Jupiter mapping.
