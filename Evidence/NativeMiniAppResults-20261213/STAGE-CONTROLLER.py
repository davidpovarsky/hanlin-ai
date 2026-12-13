import os,sys,json,pathlib,hashlib,stat,subprocess,time,datetime,signal,ctypes,fcntl,shutil,resource,base64,re
# New absent-only custody wrapper; the four product generator/test commands are not invoked here.
ROOT=pathlib.Path("/mnt/development/projects/worktrees/hanlin-ts-native-results-uid999-3be487f3-01")
SRC=ROOT/"source";EVID=ROOT/"evidence";FETCH=EVID/"fetch";RESULT=EVID/"materialization.json"
GH=pathlib.Path("/usr/bin/gh");GH_RESOLVED="/usr/bin/gh";GH_SHA256="8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb"
RAM=268435456;NEW=67108864;ENTRY_RAM=10737418240;DISK_MARGIN=4294967296
WORK_SECONDS=8;WHOLE_SECONDS=240;LOG_LIMIT=8388608;STDERR_LIMIT=1048576;RECEIPT_RESERVE=8388608
INPUTS_TEXT=r'''{
  "schema": "hanlin-ts-original157-execution-inputs.v1",
  "status": "SOURCE_ONLY_PHYSICAL_BINDINGS_NOT_READY",
  "repository": "davidpovarsky/hanlin-ai",
  "root": "/mnt/development/projects/worktrees/hanlin-ts-native-results-uid999-3be487f3-01",
  "receivingCommit": "d78f6b9e4036246d8172d0d67f856f1cea530802",
  "receivingTree": "438e2a4961efccbeabed07d4ae5c79c30aace526",
  "receivingBindingGit": "711ef1226069e85d1ed346bdf38e79db0a8802f3",
  "candidateSourceGit": "91ee148b5cc5863c4f6e57007025bec24e44e582",
  "candidateMapGit": "5653ce5189940fa2d8c66ce6471a3620ac257261",
  "candidateSourcePeerGit": "fd94d1d7c001136740406168a07a4adc0ac96341",
  "sourceClosureGit": "0d923fd57312c5dedd0115f15bd3abc84b422a11",
  "sourceClosureSHA256": "fd1d0f10e4e79bcd2bdf3f41ae4a31b21337ea81dbf069154941ee178fdd7618",
  "sourceFiles": [
    {
      "path": "docs/miniapp-sdk/SYSTEM_SURFACE_ACTIONS.md",
      "gitMode": "100644",
      "git": "74734dfa6a8dbeadab46d2f309c8cbe941649633",
      "bytes": 25258,
      "sha256": "05a265ca6c667171bb30cb0ff2ba6608820a56c95c61460ce9c99c9a03951951",
      "overlay": true,
      "preimage": {
        "git": "fb7ba12c49034a252f26ee57f0fb0532774764a5",
        "bytes": 15918,
        "sha256": "a4a4bfcbbf5b66d87c667c9d2f333f49262f02de5106999c4847e8f77cbdec02"
      }
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinNativePresentation.swift",
      "gitMode": "100644",
      "git": "b0ad267814890d693e43e531c5f2859bf1e34b5e",
      "bytes": 40618,
      "sha256": "339db3530139c87bea2b6cecece718418e57cee2e9eccb56225d0249f7feb7d8",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/Resources/ExpoWidgets.bundle",
      "gitMode": "100644",
      "git": "c6348eea875de9c0a1eff71f79de2ae4d54c7378",
      "bytes": 102063,
      "sha256": "cad96de7b40d7ae2a5234af49fecdb06e30eb44da062e5ae32dc68bd751e7a00",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/HanlinScriptWidgetDynamicView.swift",
      "gitMode": "100644",
      "git": "c40293f260de5eeffd8796497a514b0268a0d165",
      "bytes": 665,
      "sha256": "8e1241685ccf78f906f881fd47894bc46f91bb0504f91b292f8de8d168db25e0",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/HanlinScriptWidgetElementView.swift",
      "gitMode": "100644",
      "git": "c4d85040c8160179a36116bb474996bd486e2b63",
      "bytes": 2635,
      "sha256": "7372481af84e7e8991bbd77dbcf598b7ca09bd204f63ffdcb2c73d6b93dc43e0",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/HanlinScriptWidgetResources.swift",
      "gitMode": "100644",
      "git": "d384c2dcb7ba27e280957e264d3c7763a9d2baf5",
      "bytes": 4670,
      "sha256": "28ed2b062341db64975f53781064b7d523640ea5a07ccaa31e351c23635e053d",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/HanlinScriptWidgetRuntime.swift",
      "gitMode": "100644",
      "git": "10bc7ca3d33efee95b462963bd49c5f3fabda5f1",
      "bytes": 30192,
      "sha256": "0164e284ac0389b7d56dc4799ba743faebc02e32f1967ee000cac0ec2fb696e4",
      "overlay": true,
      "preimage": {
        "git": "7154d6a462e3b5b12a0434355b169afaff5edb48",
        "bytes": 28653,
        "sha256": "3120840d4ff05eb3fd9e4e47f10d9e5b104dc67fec2934df02601278a5b69360"
      }
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/HanlinScriptWidgetServicesView.swift",
      "gitMode": "100644",
      "git": "65ddbb4a54b2fba4921e6ff315cbbf2e81031530",
      "bytes": 2477,
      "sha256": "75e3086e3955db3e84986927dc49d8f5655a9366abaef0e11159f43b8023d177",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Animation/ClockHandKit-LICENSE.txt",
      "gitMode": "100644",
      "git": "73782177100c7d539d6f0abae99539491276c56b",
      "bytes": 1060,
      "sha256": "2b5c87b938161c9f49206716a34ebfba16529657e45634aee8939ec9b02dc18e",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Animation/ClockHandRotationEffect.swift",
      "gitMode": "100644",
      "git": "eb762a30deb895a0f8705e05b86e123e79f785cd",
      "bytes": 6165,
      "sha256": "5055ea7277afe42bf3fc914bd1fe4462722cf68a1e67ca24b8177f8900b3772e",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Animation/ScriptWidgetAttributeAnimationModifier.swift",
      "gitMode": "100644",
      "git": "1d1e62977066eb81fea8192278ed3783b6e2931d",
      "bytes": 9276,
      "sha256": "7ace3ba526338edd6e2762945c29d2d8e84f88420394c8ce80ec23efac2dfcf8",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Animation/SwingAnimationModifier.swift",
      "gitMode": "100644",
      "git": "ebb6bffe2fbc69720d6bb3632ff688d1e4a10cc4",
      "bytes": 4650,
      "sha256": "e1106f90fd48eca8b26b21bdc576f088991c855ad3ce47fcc1e964ccb75be0ed",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Debug/ScriptWidgetAttributeDebugModeModifier.swift",
      "gitMode": "100644",
      "git": "69899b03515a4c6c5d1add936be0d7b534db0903",
      "bytes": 652,
      "sha256": "79de4d21274385da3ff06a1083e69990f8da50d3008d9bd4441156e7bd70c4c4",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Effect/ScriptWidgetAttributeRotation3DEffectModifier.swift",
      "gitMode": "100644",
      "git": "816a9ad1d9138e88059c92438e1b660bbde081fd",
      "bytes": 1771,
      "sha256": "5fe5feb87c529694157a277c9305ca29280b2ec080bee93bf764c761c7c7e927",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Effect/ScriptWidgetAttributeRotationEffectModifier.swift",
      "gitMode": "100644",
      "git": "693e4a1b0ecc0adb0442e9568e4848d94298d4f2",
      "bytes": 725,
      "sha256": "0fcbb02e023eafae89323e31db6ea41d7e385126d1ca9031e127262149e09ec3",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Effect/ScriptWidgetAttributeShadowModifier.swift",
      "gitMode": "100644",
      "git": "b7128dd024b04b60733e029ea429159d7beaab8d",
      "bytes": 1517,
      "sha256": "5b7dfa96d2251454f6cd8f05bc6af9a18dfa69b0ceebfd048aa5e93ab3683eb7",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/General/ScriptWidgetAttributeBackgroundModifier.swift",
      "gitMode": "100644",
      "git": "bd312d48c9a5870c361e9de059bc248e12837453",
      "bytes": 5711,
      "sha256": "f960547f57144faa6b7c607e80bc231a769076256e3376ec7beaa05f0435cd7e",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/General/ScriptWidgetAttributeClippedModifier.swift",
      "gitMode": "100644",
      "git": "e7113c6f891a13e89e9935a303ecd3e19bc168d7",
      "bytes": 1119,
      "sha256": "6cbf7d96d5be2efbd09ca7bf1abc1eecfb5fa98df060b1961d24bc06dc6e9492",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/General/ScriptWidgetAttributeCornerRadiusModifier.swift",
      "gitMode": "100644",
      "git": "528a7e610f465a7777e92e4fb0cae73677af43c3",
      "bytes": 704,
      "sha256": "45a279c32e99a601cb68654ec9226b328987fd7fc7b140c99c9d3a135d75c39f",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/General/ScriptWidgetAttributeFrameModifier.swift",
      "gitMode": "100644",
      "git": "d2ec4581515d902ee84379e8b9442b6d5305e5e7",
      "bytes": 7037,
      "sha256": "57ebbad1315c3fbc86b48aec79f5e8c2a14bfc8209eee3ca09384a9854d5e9f2",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/General/ScriptWidgetAttributeOpacityModifier.swift",
      "gitMode": "100644",
      "git": "ca9a0f8eb6545c4c1496590fbc759c6dd0387171",
      "bytes": 654,
      "sha256": "43affb943131baea0a4b5dd0c7ba817f29863cdbd93d3ef4111fdb013e3248fd",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/General/ScriptWidgetAttributePaddingModifier.swift",
      "gitMode": "100644",
      "git": "00c1a269b90a3f552704aeb80223d10294b8e9be",
      "bytes": 3306,
      "sha256": "416a203d7e946bbb8a907b9a01be1835c7646a49776dd277e4e225d4a313f188",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Image/ScriptWidgetAttributeImageModifier.swift",
      "gitMode": "100644",
      "git": "b52980894322169dc8b8390beec8a7c223e4747a",
      "bytes": 1137,
      "sha256": "e56758652d71ab08cec689c82320af4bea8612fc7417618a2a19702db165098d",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/ScriptWidgetAttributeGeneral.swift",
      "gitMode": "100644",
      "git": "01d880c6c74332e086ee21bd7f956cfa00c123b8",
      "bytes": 1687,
      "sha256": "837579d921ec14adfeeac7b4c3b1f341448f2c587a9b0c7c8e5ab74abf3eb5ef",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/ScriptWidgetAttributeText.swift",
      "gitMode": "100644",
      "git": "5cb4750244a96ea1075606d60010be98eaa7da4a",
      "bytes": 612,
      "sha256": "441e3b05222c1588ff762ec3074ab7fe485ff55f39082e2fad33a42c117762b4",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Text/ScriptWidgetAttributeFontModifier.swift",
      "gitMode": "100644",
      "git": "51c637ce6e36ed7afda219003bf2fe4b4eea083a",
      "bytes": 5719,
      "sha256": "dbf56b866365155530809fb49efcffbcfed7240ae3183fe18e9c9dbcf411d4ca",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Text/ScriptWidgetAttributeForegroundModifier.swift",
      "gitMode": "100644",
      "git": "03e6d3c8d0740ace5a8fba59fad45bc5174cafee",
      "bytes": 1458,
      "sha256": "59020ef3cb119759d208e79270bd2c047e5cb69358c14edeb6ca8290ea0ea901",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Text/ScriptWidgetAttributeTextAlignmentModifier.swift",
      "gitMode": "100644",
      "git": "a570a54cb4a87c05695757d542e7bd9ed3642f51",
      "bytes": 1212,
      "sha256": "7b7b20487bfc956c42ce0b33298a8f0a7c12de08c1a597bb2c763b97dbf5fb17",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements/ScriptWidgetElementTagButton.swift",
      "gitMode": "100644",
      "git": "030f8f198653e986a4dfb4ab5f913cea7cc8d0bf",
      "bytes": 4099,
      "sha256": "10232dbffaca843c9ea2c4c013aa888c9b1d58044c1e167e7daf906b77486c8c",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements/ScriptWidgetElementTagChart.swift",
      "gitMode": "100644",
      "git": "1a3e4d93c0109edfa616f8af8ae95541efb0802e",
      "bytes": 27457,
      "sha256": "9b77de749cc363bcb7147375730313b9278ea4f10a375b7fd8e541bcfccf961f",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements/ScriptWidgetElementTagDate.swift",
      "gitMode": "100644",
      "git": "6987ae324f4074437aac50d12599d3516b7ccc2b",
      "bytes": 3121,
      "sha256": "1247f4d44e566d3c2a08dc9d674a7fc08ecac6b16737cc39bf1892fdb9286446",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements/ScriptWidgetElementTagExtras.swift",
      "gitMode": "100644",
      "git": "71c0f4227fbf7dd1db1f3eeff6e52044e4fe069c",
      "bytes": 12023,
      "sha256": "4d1267a89e671b81a3c34e0f44680465956af24c0a60b650297870f64c51fd85",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements/ScriptWidgetElementTagGauge.swift",
      "gitMode": "100644",
      "git": "b8cea0442366001868319b6159ed72bb848ee8a8",
      "bytes": 8335,
      "sha256": "7593173bc92518112fd76d289503fb410a2e4c7c2fa6650b63c7587591bf3cbe",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements/ScriptWidgetElementTagGif.swift",
      "gitMode": "100644",
      "git": "c5767f4d4a560a33eb5bd1d4182bfeb1c596bee8",
      "bytes": 7963,
      "sha256": "8aeead9cd540e565ab6b1cd2f168ad0001701cc30e583786d7a7bffcf61ce06d",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements/ScriptWidgetElementTagGrid.swift",
      "gitMode": "100644",
      "git": "02512b47c72aa302d26d913e897508d99f7698a0",
      "bytes": 5123,
      "sha256": "14a57077b13cfb47bd485a752ae27870aca8b213daba44da85f5578e63addbf5",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements/ScriptWidgetElementTagImage.swift",
      "gitMode": "100644",
      "git": "4f713dccc0c298f47041bbbfec7e6e361d7c899b",
      "bytes": 13572,
      "sha256": "d075f2e5e2776f859695160b1482fa99600589234aaf340ef03ae38b8fb5f0e3",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements/ScriptWidgetElementTagLink.swift",
      "gitMode": "100644",
      "git": "f361530b810fbd207a124b11f8f74f59ee6c7c7e",
      "bytes": 2119,
      "sha256": "94fef7c6700785d51d46d321d385e483f3c9b5c6175bcb17dad72f86b0b4817a",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements/ScriptWidgetElementTagShape.swift",
      "gitMode": "100644",
      "git": "750f87d9204718bcacc986c99074afc346bf210c",
      "bytes": 8640,
      "sha256": "39ffb53d22a1a01fce310e3503d828478341aec60bffe425e21ea65bc2d60ac8",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements/ScriptWidgetElementTagSpacer.swift",
      "gitMode": "100644",
      "git": "de79daa92ff75adaf5ba272758afcc0894301406",
      "bytes": 438,
      "sha256": "a04e4665e5ee585b7936027be34d4a724c1aaabf5fcc8cb1934941b1b497143b",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements/ScriptWidgetElementTagStack.swift",
      "gitMode": "100644",
      "git": "5468218d9245858c4e4d380fba27135d315b6758",
      "bytes": 8483,
      "sha256": "88bc7858b237c269ea5551cefd5ba9ea014897f2d4d6032f171a5db43a3a9b2f",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements/ScriptWidgetElementTagText.swift",
      "gitMode": "100644",
      "git": "ea184dcddcc6cf0f7b3264fe4d2bb2c783f67ea1",
      "bytes": 1007,
      "sha256": "0aeb8bcb8953c39cc4a1f440e66ff07281c34203fd79d982feba09d062fe9549",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements/ScriptWidgetElementTagToggle.swift",
      "gitMode": "100644",
      "git": "2f9c2fc03ebb998b62d52eff62be44611c00c659",
      "bytes": 3194,
      "sha256": "74087e81c5fd3c5cac536c945410b668c72112a58f05e37708524200aea456b8",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements/ScriptWidgetElementTagZStack.swift",
      "gitMode": "100644",
      "git": "f35009725a6c415fef4f25b0a7321478629c2fd3",
      "bytes": 827,
      "sha256": "70424ae1eb2dd629ce1b59c30f96ce2fdfe517c82ea6f8d14cdf5e9788f3cd7b",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/ScriptWidgetElementView.swift",
      "gitMode": "100644",
      "git": "b8a7db9444e2ff3a05b229359e69b33699ed592e",
      "bytes": 6916,
      "sha256": "55ef079020840873491c983687a2839b7da84ee80f4270fb7d4ad3b91d1fc1b3",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/ScriptWidgetRuntimeElement.swift",
      "gitMode": "100644",
      "git": "2575d8fc0f23f7d0d5e2ac9ceeb28a56b893da16",
      "bytes": 7415,
      "sha256": "01700ef51410fbb254fe2d44267c15e1c0e1bd19cbeea6be55807504f722de87",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/LICENSE.txt",
      "gitMode": "100644",
      "git": "d645695673349e3947e8e5ae42332d0ac3164cd7",
      "bytes": 11358,
      "sha256": "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/MIT-previous.txt",
      "gitMode": "100644",
      "git": "503a8252bcbec9a230424b39473ddb920e49b645",
      "bytes": 1071,
      "sha256": "ffba69d85a7743331776b725f9834d171dbc74a880776f87e44544fa82df21d2",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/NOTICE.txt",
      "gitMode": "100644",
      "git": "f7cc5d243badda230e6afacde0b31907d2548fa2",
      "bytes": 621,
      "sha256": "9c66a31a160e44905959f8e02f59f91325439e75e869d9ef7de52ad1983a1a06",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Util/MineGaugeView.swift",
      "gitMode": "100644",
      "git": "e65fce1a3a75ee6123ce50a62ee2da1fbb211674",
      "bytes": 5804,
      "sha256": "925deb00b1dc893b3bd94fa4890d234c667fe1b131106343ee31b10317e18e46",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Util/MineRingView.swift",
      "gitMode": "100644",
      "git": "65547b2b907496559ce7d79fb93d9b9f48f8836e",
      "bytes": 356,
      "sha256": "77738eb7a15cb1ed538510431bc06ea771d518c79a1740c018e509f6ee013f54",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Util/ScriptWidgetElementColor.swift",
      "gitMode": "100644",
      "git": "e2411a719c4dd7d08efe5ddd1a204e91d14afb99",
      "bytes": 7577,
      "sha256": "86332a92b2e49d08cdbddead5ead6b72e21499f7c1b808f33cb3dc74b70fb7f0",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Util/ScriptWidgetElementGradient.swift",
      "gitMode": "100644",
      "git": "79e50f5dbc0da20da99247cabaed612b7856f7a4",
      "bytes": 5346,
      "sha256": "3e08a463970ed8e8ed63df5f8fb39fee0261f397c0648f1c7849486fca4bc14b",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Util/ScriptWidgetElementPoint.swift",
      "gitMode": "100644",
      "git": "304a82ec6ca796cc7badd99b97fd5d8e2ec90aa0",
      "bytes": 1206,
      "sha256": "c312b0e86709aed3250b96b1915c37d1bd2754f5cad3040e538cb53cad8779ca",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/HanlinOriginalScriptWidgetArchive.swift",
      "gitMode": "100644",
      "git": "f2e5a840a755f05118490dbedd85df013dff0ae3",
      "bytes": 1065,
      "sha256": "7d5ccfd581640690601e58cef9822dac34ba02320a0e708595ef54987933f7bb",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/HanlinOriginalScriptWidgetConfiguration.swift",
      "gitMode": "100644",
      "git": "8c31406d427f86caf4de6e8e3b615e1a1fc77117",
      "bytes": 6328,
      "sha256": "4bcf3b53a0a308c7c777cee946872076d87f3541c07913e2f8026fd7b0ace897",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/HanlinOriginalScriptWidgetControls.swift",
      "gitMode": "100644",
      "git": "6500ef152e863d5ab9a191cce73567251703ab9e",
      "bytes": 3638,
      "sha256": "f79c2efa49d41f215a38293d9dbd068283af9d49066878f5a67c6da03b383063",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/HanlinOriginalScriptWidgetEnvironment.swift",
      "gitMode": "100644",
      "git": "afbb3e30924292e3c041398f76b8294a506c0d86",
      "bytes": 2105,
      "sha256": "4e4cc8d5cd867e7aa17736ff5d69b7e5a289b8d9bf362f7527ae59a198272eb3",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/HanlinOriginalScriptWidgetSession.swift",
      "gitMode": "100644",
      "git": "cc6beab4ed6d5c5140f6c1acd92db55e1d9638bb",
      "bytes": 16998,
      "sha256": "6369224e16ec4de0dd5cc9a891c0241136375db0a86da8466c7a4dec867cb520",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common/ScriptManager.swift",
      "gitMode": "100644",
      "git": "ef17b9b6dfd7459351189e5f2e7c4051f68e8f61",
      "bytes": 87370,
      "sha256": "78d3cb2f3e062b8afdf450f8a687e2a8d8e0cd2c4804640c26f45f381061a268",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common/ScriptMetadata.swift",
      "gitMode": "100644",
      "git": "60bbcd21af7147ce68d1a1c5d52a31a3d289c115",
      "bytes": 40126,
      "sha256": "d4ce94800764c0b11386a6012e1fe8cc83152c174e560d6896d253993c4c7b0a",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common/ScriptModel.swift",
      "gitMode": "100644",
      "git": "206dbbd25db2b0d1cbb3676b2ddb947387b83792",
      "bytes": 1650,
      "sha256": "7396a815f5c31e6ad08c6606230304bca663f1caa7789659138e4c66905a4379",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common/ScriptWidgetCloudJSON.swift",
      "gitMode": "100644",
      "git": "6f8399143da777fc590c293c5931699b870a72d9",
      "bytes": 21585,
      "sha256": "d26babdd82bf9ae3ee3288727966c005a3689061a52b7034e00002efd89b9705",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common/ScriptWidgetCloudJSONView.swift",
      "gitMode": "100644",
      "git": "5e93b7222c899d3a35d1f7f189e418a9a398d898",
      "bytes": 5976,
      "sha256": "23ae017217072997721d8b18251f1960ba6e07b94b2f43a4733925ce0883d9d0",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common/ScriptWidgetDiagnosticLog.swift",
      "gitMode": "100644",
      "git": "82cc58a300ee631600df114249a8faf59c5ca00c",
      "bytes": 13436,
      "sha256": "c68303b43000c1d960a3af3531a4c683cfde454ef5f7de3a1841ba643f4b537d",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common/ScriptWidgetPackage.swift",
      "gitMode": "100644",
      "git": "170b0fffc76956b1fa3d75dd6e1f98670d6d7688",
      "bytes": 102752,
      "sha256": "6064a2ffcaa70cc3c495f638137b0f23ffe7a4029fbca216745d6df09ebc1465",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common/ScriptWidgetSettingsView.swift",
      "gitMode": "100644",
      "git": "dfc517788402bc33808762840da1635252532250",
      "bytes": 18718,
      "sha256": "ca0aec25fc1af5ca277bca13a0ce11c0caa735a1950a5293126292d594687a7c",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common/ScriptWidgetStorageProfiles.swift",
      "gitMode": "100644",
      "git": "54c1f1e8ba6eaf3c55c7c02aed8278217fec539e",
      "bytes": 68785,
      "sha256": "be79fab13007a56269c763d2d6278f0b4213099f4ad1b80b0bab83c8d82d3591",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common/ScriptWidgetStorageUpgrade.swift",
      "gitMode": "100644",
      "git": "720c5becfecf0c1d4dc5a5a0f55175e127961d47",
      "bytes": 7336,
      "sha256": "29df6a3af86343a2b97677f410691c35b16f2ec57d9bed6b62af404c62990ff3",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common/ScriptWidgetSystemAccessView.swift",
      "gitMode": "100644",
      "git": "028ebe5a65292c145ac788d7d8a632cd6a92ff65",
      "bytes": 11461,
      "sha256": "07459e60d68dbb65b1c87d6a1ba4af940a2f6322e7d114bc914e3c9b56051323",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common/ScriptWidgetWeatherCity.swift",
      "gitMode": "100644",
      "git": "0b16b1bccc3491c0716e6fc7c761eeaa4b3fb99e",
      "bytes": 198,
      "sha256": "0d33882adf4f7f9281f38269ebd6648244b00b1287ed15250cbb2d444db03a61",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/LICENSE.txt",
      "gitMode": "100644",
      "git": "d645695673349e3947e8e5ae42332d0ac3164cd7",
      "bytes": 11358,
      "sha256": "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/NOTICE.txt",
      "gitMode": "100644",
      "git": "f7cc5d243badda230e6afacde0b31907d2548fa2",
      "bytes": 621,
      "sha256": "9c66a31a160e44905959f8e02f59f91325439e75e869d9ef7de52ad1983a1a06",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Plugin/ScriptWidgetDataSources.swift",
      "gitMode": "100644",
      "git": "ff1afdb5e226d3ba25b186f60690cb8351fc7b7b",
      "bytes": 27485,
      "sha256": "66dbe4636679810bf67e58f1ee65003832e5e5136f8d7db6981976e794c57f21",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeAlarms.swift",
      "gitMode": "100644",
      "git": "ab3b623117797db22fe7fa0e2f1988823259a0d5",
      "bytes": 9939,
      "sha256": "9cec76b2b03a9baeab08098b958e4929b70a38bb6c016acb7c6ce788f21e3a5f",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeBluetooth.swift",
      "gitMode": "100644",
      "git": "ed84052156c5034109b493ee4d2c9e3b2946a4ff",
      "bytes": 9630,
      "sha256": "a0f9efdccdc1c24969acc623984b47570d86d3d716b1b7bea1d81bc9cf9e1902",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeCalendar.swift",
      "gitMode": "100644",
      "git": "622b8fad1c880e8c55dd95221c0fdbdc778deebe",
      "bytes": 42526,
      "sha256": "3d53255e67ac372be584b57fe9d3c2b9720bc90d1f88ccc507d9eaf1b242058c",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeCalendarWrites.swift",
      "gitMode": "100644",
      "git": "69cd9347e42e00ca98da1f2ea49f9f9c47eef3ff",
      "bytes": 5768,
      "sha256": "01a62e3c7bc201cb8c3efaf197ee2aa5ea3014dc6a27e4bcd88f3456b66af5c0",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeCloudJSON.swift",
      "gitMode": "100644",
      "git": "4c3f4241fc67576d9c306fadf7f2219069909403",
      "bytes": 5588,
      "sha256": "cd07d173ac02b52475dc81cb722ee3be39626fad110c935abab2300ee6be3a37",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeConsole.swift",
      "gitMode": "100644",
      "git": "185b2406f4500c6961a422ab542fdb8324656563",
      "bytes": 730,
      "sha256": "ad8f57abd7c175e91d874c6c09c0abd1a05f527a5e387ecb484737419f57774e",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeContacts.swift",
      "gitMode": "100644",
      "git": "982e4feed5b0af402b868f33fe74c7c6570ec0ca",
      "bytes": 2880,
      "sha256": "0c3a85ec23ed8263ec810c5b265f01af001a77a858623d87475c8019658a9def",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeDevice.swift",
      "gitMode": "100644",
      "git": "5c2178970baaa24f2acdd757c542c8f5202a624f",
      "bytes": 5349,
      "sha256": "9e88549b24a86c471afb4b5fb68450abaa84229a617938b47013ae72e1bb2922",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeDocuments.swift",
      "gitMode": "100644",
      "git": "2f33c258d5a1541044388f6456effa5ab0626927",
      "bytes": 5838,
      "sha256": "8b7c1b6dee0c3fedbccadd656c581b95917a176f6e23423db61a25f51f608552",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeFetch.swift",
      "gitMode": "100644",
      "git": "6d8be6a21c1a3d35472825464eb1c3f0426d56fc",
      "bytes": 17233,
      "sha256": "e21e968750633829a31010cacc448387d2d975c241b46b13880e2e82725f2b80",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeFile.swift",
      "gitMode": "100644",
      "git": "664fa4797f60f67a6e390c888ea33d9b21cbab7d",
      "bytes": 2193,
      "sha256": "ac111e89f1f7a8be1930bfd2f7e111df22e34100a0db000a9ebd12501addfa58",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeHealth.swift",
      "gitMode": "100644",
      "git": "8be5e3cd0c800fab90ca07107ca32eae8c18a62c",
      "bytes": 40800,
      "sha256": "7c9c2cde82ce9eeb8736ad09cc13de9eb647b9d05fffd631372f9379c6d6b72c",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeHealthHistory.swift",
      "gitMode": "100644",
      "git": "888a36837e1f25995e21b7de94150d22c07ae4aa",
      "bytes": 4253,
      "sha256": "3ff770753d3419c80efa973f62c6f6d46334c66392067741f382e75260921af9",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeHome.swift",
      "gitMode": "100644",
      "git": "e85e066dfd0d711f98670dd5ed2cee8c57cc587a",
      "bytes": 8926,
      "sha256": "d9548a2cfdac8eb02026fd526ee2042edd515a55cae69aef573fb27876f33d21",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeLocation.swift",
      "gitMode": "100644",
      "git": "3275596e038a6b0534b2783258f68ed87ca096ca",
      "bytes": 34378,
      "sha256": "e3556666cd01f25800a60586baf8f5b4048e47aface72cfc3e0a4ecf96296c8f",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeMaps.swift",
      "gitMode": "100644",
      "git": "665cee8d57485fbc2d3af7d3c3361ddcd20128e8",
      "bytes": 9376,
      "sha256": "b9a1ec2b87723bdba8218585710f77eec686b8a2f60b44559cb6af3c9a4f7f1d",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeMusic.swift",
      "gitMode": "100644",
      "git": "1f6bca2ff37664feed862069df1d8d4c79425073",
      "bytes": 13658,
      "sha256": "7c9e2d5bf78419506e68136880e3ea831007748ad235052c20fb73bcf34230c0",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeNotifications.swift",
      "gitMode": "100644",
      "git": "a52f95aae8cd03a35f769e4fcd38f7d0653445e5",
      "bytes": 9324,
      "sha256": "59a9580018b112427764dbb1a78422c2eb5eadd3173458930741c4c022d3f087",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimePhotos.swift",
      "gitMode": "100644",
      "git": "9cf02f215bdc6d0cb314326c811e13a5b86bbe8b",
      "bytes": 28055,
      "sha256": "088b38e8f72fcdc632aa9ee5d9c6b223fb8ba6551275e81b06728e99c81f6db7",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimePromise.swift",
      "gitMode": "100644",
      "git": "bc003400aae0f91c7c4eda87073d7120be855ffd",
      "bytes": 3999,
      "sha256": "98d40a32ac40bb4488dc21205b852aea2c552e80294657ab6dcb6fe44285dd4f",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeReminders.swift",
      "gitMode": "100644",
      "git": "53b1854097eccac1bd4e8800a2eb84e8e405785a",
      "bytes": 45814,
      "sha256": "bdfb9e12d7b13337767071b5ef3812e9f3be0462d779348bf30bf25c2164c75c",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeServices.swift",
      "gitMode": "100644",
      "git": "723b315ff73225e8438a24d102a049a680c6ab58",
      "bytes": 8988,
      "sha256": "d72e6e4fe457bb3f628f7dd14f03f3681c2f7d9765e3bf59527109523e2901ec",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeStorage.swift",
      "gitMode": "100644",
      "git": "4b765a67b00404d09c13678a70a4b99ab622ef4d",
      "bytes": 10014,
      "sha256": "68d03e9712e1a13cb5db9581a651e2acf81fe68edaacfe6ae49e0af587e1beba",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeSystem.swift",
      "gitMode": "100644",
      "git": "d5ed4187c43fc8c53f2a5b74fea3001ff8c60099",
      "bytes": 13240,
      "sha256": "e860b4d54bbc1cd653a83b917155dfeb8bc37dfe7469b70475ca4d01ccdc31e6",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeSystemServices.swift",
      "gitMode": "100644",
      "git": "4825eeaef06796213432dd52e042b4828783e122",
      "bytes": 13779,
      "sha256": "f2760139fa976eb6d6b5a9f22926a32dea1b4b36eec8ff28b283019d5f4e34b8",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetRuntimeWeather.swift",
      "gitMode": "100644",
      "git": "e9ec972d03c0b6422a7facbb6fd9144a41a9145c",
      "bytes": 6136,
      "sha256": "23bfcef1ede4b6464eb29d9095bc53696876ac0981bcbadd5b0ec75d4ad79749",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetServiceAccessPolicy.swift",
      "gitMode": "100644",
      "git": "da26513e192361018cd0c002c7fd0a2550fc5805",
      "bytes": 6786,
      "sha256": "2952863b469cc93e9fbe545290f6210ef53f0c085aab67111aa63b8b332b01b0",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetServiceAccountsView.swift",
      "gitMode": "100644",
      "git": "4ec8dad2e75fd595da47b8a9dcda896e1888477a",
      "bytes": 9754,
      "sha256": "7517b058087288d507086c0783a8f59d41b6f6d63fb6c2979be2382074d74c99",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetServiceAuthorization.swift",
      "gitMode": "100644",
      "git": "f35bf6bc4ac94f7983985985a454b7eb46d8ade8",
      "bytes": 5128,
      "sha256": "006adc7048ebc1de0432e38dc4c58cda206280457513fd4c3c3ff2576c39c21f",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetServiceConnections.swift",
      "gitMode": "100644",
      "git": "da62ddbf44046b6f170c9eb5f48bc94c82a65a14",
      "bytes": 8745,
      "sha256": "24c073c04156659df1a77976b15751c91f3e202ee7bd27bc3ded420ba44c9c74",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetServiceCredentialVault.swift",
      "gitMode": "100644",
      "git": "a688ef8b4be7ca549ea72e3400305f10423968fb",
      "bytes": 5373,
      "sha256": "bcf3d0061a90d8f458c1257ad5982767f927001f3fc199dc823cd3b7f515451a",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetServiceTransport.swift",
      "gitMode": "100644",
      "git": "88f3ae57d570fc7e4515c5a9e77b337b98fd57f1",
      "bytes": 14712,
      "sha256": "1312ac317ead67b8fa32bc581350c6c8b293fe1724b56d680f853cecc5452b3d",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetStorageFiles.swift",
      "gitMode": "100644",
      "git": "18fae0d23ad289190f87832c1a0c90139a136be7",
      "bytes": 39980,
      "sha256": "961c3b3242be4d669b8a10e8f79f9660297323f92798899248db3d12e3e79aba",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetStorageLock.swift",
      "gitMode": "100644",
      "git": "1d7a790ca6659c2329c20d7c52770f947fb3500c",
      "bytes": 10245,
      "sha256": "98d1e5d58c8ccdb01b973f07f4c24d044147f334a74a3eeb9ca80e6487d8a5c0",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetStorageNamespaces.swift",
      "gitMode": "100644",
      "git": "6716e713bf92a71d2ef4a769301d55ae8143118d",
      "bytes": 86119,
      "sha256": "bd359b4ec67d5f1d0c560970afb957b36962dcaf3e85eae3b5c72039539cf7ee",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API/ScriptWidgetSystemAudio.swift",
      "gitMode": "100644",
      "git": "b91219b175a736f6e74f2dec04b366ed851df822",
      "bytes": 9276,
      "sha256": "7432763f2043e30c34a0a05378bf2a878d29d092d38402d0c2de0e7ab8fd2c41",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/Component/ScriptWidgetRuntimeElement.swift",
      "gitMode": "100644",
      "git": "4f7fd743146565f1f0bd24451d293fa8f992419d",
      "bytes": 7381,
      "sha256": "0b8175587580d14f71e3dd6b0b6d540cb92e637b5d4c111ac2100370f2ef0090",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/Runtime/DeepLinkDefine.swift",
      "gitMode": "100644",
      "git": "308504e9057c774c4ab806c2c45619414a81f007",
      "bytes": 241,
      "sha256": "9615881c68517a5fccb601abf6a4bb0d765f63e70bf6da8a0ca879aec5477bcf",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/Runtime/ScriptWidgetAppState.swift",
      "gitMode": "100644",
      "git": "c0bb4277bcf8aa9bfd164ebc7199b8e7567fb95b",
      "bytes": 380,
      "sha256": "dd15a508b6c39b97c611643c4f5ee71fbbee9581b2c10711c5d00159c2659c3c",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/Runtime/ScriptWidgetRunningState.swift",
      "gitMode": "100644",
      "git": "16d77bbfba6499183d665579e24a109c857463c0",
      "bytes": 18383,
      "sha256": "e6fda88f2322a888bb1f94dc4f354290f137406205003fefb3413c62ffcb479c",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/Runtime/ScriptWidgetRuntime.swift",
      "gitMode": "100644",
      "git": "23f1fac63e0d3c24e91ae1f2a35b5940ef649f98",
      "bytes": 78356,
      "sha256": "f2e7c7a7e230125531fd54a41afd3d8d76884ddc08280e6338fd446fbcabce86",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/Runtime/ScriptWidgetRuntimeDelivery.swift",
      "gitMode": "100644",
      "git": "2e22a3be073b9d932ca3acd2003419bfc83140bb",
      "bytes": 5491,
      "sha256": "88fa1a39808ddec1f3336b284ab773dfcfb9838ad004da6f1467ae4b4a63839f",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/Runtime/ScriptWidgetRuntimeDiagnostics.swift",
      "gitMode": "100644",
      "git": "35c7d6abc0d4e1b1096fa3f21d2c2430f01c230b",
      "bytes": 4442,
      "sha256": "67fa58dfe4e59209c1b56f927844c51a1f2ce28c03361127b5afbcd0dc0e7307",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Resources/support.bundle/core.js",
      "gitMode": "100644",
      "git": "dc20f84735ca553e83d606ab06807593151a907a",
      "bytes": 2805380,
      "sha256": "01546b893cd7951ab5e3dce30009b0e684022f334e9a49d4b498b85b4c4bf163",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Resources/support.bundle/moment.min.js",
      "gitMode": "100644",
      "git": "57cd2d4f3d3d8b64a34577593a9be3be50503e1b",
      "bytes": 58862,
      "sha256": "73de4254959530e4d1d9bec586379184f96b4953dacf9cd5e5e2bdd7bfeceef7",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Resources/support.bundle/util.js",
      "gitMode": "100644",
      "git": "7b31855c353f2884c9a909da6695989ab5820952",
      "bytes": 1025,
      "sha256": "08f291ad3d1ddcc0a9c7637bef13506a978b7d2f47da1a69e8adaaf1618ba642",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinWidgetCompiler/Resources/core.js",
      "gitMode": "100644",
      "git": "dc20f84735ca553e83d606ab06807593151a907a",
      "bytes": 2805380,
      "sha256": "01546b893cd7951ab5e3dce30009b0e684022f334e9a49d4b498b85b4c4bf163",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Packages/HanlinPlatform/Sources/HanlinWidgetCompiler/Resources/prepare-widget.js",
      "gitMode": "100644",
      "git": "75d2d98dc381d07a37a6a83e13c3214b64813c9e",
      "bytes": 11782,
      "sha256": "5053e0587036008a1ae85d24b4d469271d5f6c880e1a1244e752ec436b32813c",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/Expo/miniapps/modular-text-search/native/search.tsx",
      "gitMode": "100644",
      "git": "d4effcac5ca3e0df27ac6d8d4a723b7cdf65f76a",
      "bytes": 9790,
      "sha256": "e1e94967febb0f8aea8be64296e9ad384b7f65d29f7744d7cd39dcfcf775a15b",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/Expo/miniapps/modular-text-search/native/src/engines/preferences.js",
      "gitMode": "100644",
      "git": "ba665fa477afe1d00ffc0382830ab7cb69f4fa5d",
      "bytes": 775,
      "sha256": "124ed5937e1a69f51657d8c9bc58b7326269bc2ea77510fc9a6fafece5cb43ac",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/Expo/miniapps/modular-text-search/native/src/engines/registry.js",
      "gitMode": "100644",
      "git": "df7355ee3fe5c590dd6d9783c32202c4d47c9b64",
      "bytes": 1317,
      "sha256": "9be4d34fecd98447cb94585be1b5bd589a5a0cbe47c726905a398bfd3d4a09cb",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/Expo/miniapps/modular-text-search/native/src/engines/sefaria/client.js",
      "gitMode": "100644",
      "git": "ca6044e48c67b5cec70519e719c73127a69b4439",
      "bytes": 4889,
      "sha256": "c2221c450bf897c69f2796e3a9867384abc0fefa3d29f18e59a2bd24c64dfd2f",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/Expo/miniapps/modular-text-search/native/src/engines/sefaria/constants.js",
      "gitMode": "100644",
      "git": "854ec6c47910ca722e46b6971fc4119adca4bc36",
      "bytes": 1177,
      "sha256": "f6dc8d774ac727b25c3ff278f514ee6f6d0ddd9b74541c9c96d3fec246f7601d",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/Expo/miniapps/modular-text-search/native/src/engines/sefaria/engine.js",
      "gitMode": "100644",
      "git": "2a4a43e4a72f793370d59780c02c94a792c81933",
      "bytes": 1607,
      "sha256": "0fe3b94e5ef58a668990270761336ed5fe200a7472fe853a5e614b1ad64929c3",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/Expo/miniapps/modular-text-search/native/src/engines/sefaria/searchPayload.js",
      "gitMode": "100644",
      "git": "6ee8c9ed673d0a787a035c724fabd12099e588ce",
      "bytes": 3132,
      "sha256": "6e4c77c4248d0d1ae84d6172bd184a1d61594250517a545dae53fb09723b85c5",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/Expo/miniapps/modular-text-search/native/src/intent/snippetDefaults.js",
      "gitMode": "100644",
      "git": "8b7181362b3a446f99e39ab8146f7b95a5514d1d",
      "bytes": 1648,
      "sha256": "82b15d94edeeda146e04a90a6fa35e44cfbbff891acdbd0bfc3ab3f4cf212809",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/Expo/miniapps/modular-text-search/native/src/intent/snippetViewModel.js",
      "gitMode": "100644",
      "git": "ca4410c71905d8355c29bdf34dc7b063d838db4b",
      "bytes": 4531,
      "sha256": "22853b612b79dfe8e3d13822417cf7d63ba55144c29111bf9be533adb6a68787",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/Expo/miniapps/modular-text-search/native/src/logic/localization.js",
      "gitMode": "100644",
      "git": "d3a7ca40c3fd234af6ce866854e18d7e917a4e5d",
      "bytes": 9792,
      "sha256": "d3469b6512a6b9cf02d87ac0fa348b8d29bae0f21443f85af11965db3e98d873",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/Expo/miniapps/modular-text-search/native/src/logic/searchGrouping.js",
      "gitMode": "100644",
      "git": "1f7f54073ea5ed486fc1d16476589b5542d3161f",
      "bytes": 1475,
      "sha256": "d7f8fe70f0355878624c2faa356f9cad88032cd7068aa7cef5763dd239af0424",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/Expo/miniapps/modular-text-search/native/src/logic/textUtils.js",
      "gitMode": "100644",
      "git": "ea15ffce16cce406a445d2b97a1466aa3576a46c",
      "bytes": 2060,
      "sha256": "23a5ed4e316acf547ff7505002e10d451f559b56f957cb45ada6e9da324453e0",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/Expo/miniapps/modular-text-search/script.json",
      "gitMode": "100644",
      "git": "7a686c32dc464bc3cddfd6cba80363088add0eaf",
      "bytes": 6278,
      "sha256": "0e3a60518a57f596c0bb932cf529b547980daba390fa19bad7a07f633636371f",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/generate-scriptwidget-service-types.mjs",
      "gitMode": "100644",
      "git": "346cd08b01ee0476514b442aadd1fd2f0d3da103",
      "bytes": 19542,
      "sha256": "165a69a9ce33412455f49f5805afd0ff12590b3c53b49b12931e21d22b2ded0c",
      "overlay": true,
      "preimage": {
        "git": "ec6369a88b2651f854e31fe50439f82f48a47e8c",
        "bytes": 14899,
        "sha256": "5b1fb83e86b7993d98d333ce9c3af31da5b657b94d571b035f8dcc75217d2d47"
      }
    },
    {
      "path": "Scripts/MiniApps/native-presentations.d.ts",
      "gitMode": "100644",
      "git": "53c7cd5e650d7e740b2194939cc6b0e4e4b7722d",
      "bytes": 7332,
      "sha256": "4cc1766e4a259df07a1b53135f1b21b2480e31280f83e9264c4147e3df98b35d",
      "overlay": true,
      "preimage": {
        "git": "93d9fb768b70e3b3dd990d90980aaa39246aa00b",
        "bytes": 6577,
        "sha256": "815624960e98b6f1c53754f5b5ebaebcdb9addf80a4162e4bfd42c6649917e82"
      }
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/components.d.ts",
      "gitMode": "100644",
      "git": "da341551b8e60ff9e8bbcc42c6f277e7c64ad595",
      "bytes": 5240,
      "sha256": "6a58b4510a4f6ed0b4fb35ced943f25d9748bcd4d9f290af021ee4cad3263651",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/host-globals.d.ts",
      "gitMode": "100644",
      "git": "357e2a8801701cd7a9673c147c16f4b451075bed",
      "bytes": 2528,
      "sha256": "603148dada2fd81794f8bd2953e6da8aa3f4aaf8bed1176d50435c31b1136c7a",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/manifest-validation.mjs",
      "gitMode": "100644",
      "git": "c74104ae20d6bf144e39b0aa1c3ac94d430dcb8c",
      "bytes": 14051,
      "sha256": "4cb9c27759e9593ef5c539e1ca37fda89b75ab33bfd04e301468751e22b9f149",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/native-api.json",
      "gitMode": "100644",
      "git": "5ce107ff9171767cc20fb46d05da6dda05b20003",
      "bytes": 73769,
      "sha256": "3a58fc8f598f4eb0af25ac6b7aedd94c2e257e4e517a6c09516408306f43512d",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/original-api.d.ts",
      "gitMode": "100644",
      "git": "fb1805eace0ae57e3f32d68ff27bb47c50c62f60",
      "bytes": 21160,
      "sha256": "a934caa95793a2411f7504c38663b08ae3f92b6588c39dc97f95fdbbcb19a03d",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/service-shapes.mjs",
      "gitMode": "100644",
      "git": "50c23f2f2ad781d6b049e19b58af6697578291de",
      "bytes": 4115,
      "sha256": "5dc2ec60cabb1c8eae83ff967242fd9e56082709afc3eb65bfb9dc689335f3b5",
      "overlay": true,
      "preimage": {
        "git": "3b5a426176d7c9d579c7fcb69a8ce5fb58e0c3d5",
        "bytes": 3988,
        "sha256": "eed9da2be6229161f5781c29ee47c2535383b36bfa1c09556a67008ea073a57d"
      }
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/service-types.d.ts",
      "gitMode": "100644",
      "git": "bddc3cea56f3d9bd5eae1bbd552dd51fc5e7c0f5",
      "bytes": 7728,
      "sha256": "42d26e730c48129a783b0e6759170d5145ffc9fdaaa6ec1bba3c8ace861bc797",
      "overlay": true,
      "preimage": {
        "git": "3ab3ff7848240f561f0a87d94a7d4886b8e1b579",
        "bytes": 6885,
        "sha256": "3707e0789f902ca0f6d73a441bfc198a83860f6be8e2675ce7cb38eca2ec6c02"
      }
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/settings-validation.mjs",
      "gitMode": "100644",
      "git": "21e82e3591fbc8f88490678847a0ab64c9ca4bb2",
      "bytes": 6889,
      "sha256": "fd98665b18ddfb09c1b954a013513e344002807cb80bddb572abceadc9baa3dc",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/tsconfig.json",
      "gitMode": "100644",
      "git": "8c971f725492ff7ec6f5134b3755df18abb8af27",
      "bytes": 362,
      "sha256": "7c3f30d1c5e0e38a5250930cc62aea4a47e1cfd9a9dbe5110f5796f0e6bf2e2b",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/upstream/dataAPICatalog.js",
      "gitMode": "100644",
      "git": "d350baa5e19517b32ce83c78e191e04a713f3986",
      "bytes": 50590,
      "sha256": "e60ba028911218462660b1b7d4e196ce02ef169b1531a5d8ba0644a0148f736a",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/upstream/LICENSE",
      "gitMode": "100644",
      "git": "d645695673349e3947e8e5ae42332d0ac3164cd7",
      "bytes": 11358,
      "sha256": "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/upstream/NOTICE",
      "gitMode": "100644",
      "git": "885cae4bc3587ea750e8f15e543d2358d4306c54",
      "bytes": 592,
      "sha256": "39d8aedeb5890cc1a1cda786d80b0133faf27f72df1158beacd1406ed275c249",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/upstream/package.json",
      "gitMode": "100644",
      "git": "089153bcb5adf57dc25f206a9dad3114c9cff80d",
      "bytes": 18,
      "sha256": "1239d4d885dcad42201a27ed9324f8f0f760b78700d8db9ced39a511cffe7eae",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/upstream/provenance.json",
      "gitMode": "100644",
      "git": "19e4a5edd50d0d2953951b09a13b5b7599d03430",
      "bytes": 1868,
      "sha256": "2d5296b4caac0f51e71b1a97cc6e1c8af87eec0450d18843e12e392a616f1248",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/upstream/scriptWidgetAPI.js",
      "gitMode": "100644",
      "git": "1fae4232f1c180ed92afcc6a0e5d800c7dfc3f14",
      "bytes": 16302,
      "sha256": "11651690dce50b4f1505be5f4a90f228fac00fe2cf22b27efebd1645edcd4e61",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/upstream/storageAPICatalog.js",
      "gitMode": "100644",
      "git": "00cc0440463e0d9f88f61325a6fe7f78f0c99c58",
      "bytes": 2067,
      "sha256": "9b9cb5e46575b38697d56d0263fa147d50cd9bef6685f82ddd175ebe561b9f45",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/upstream/systemAPICatalog.js",
      "gitMode": "100644",
      "git": "73a003e7444444f2278e4398499c1cfbf8abb0ae",
      "bytes": 23085,
      "sha256": "78f83702de1766718ebfde97151a373094fe38f2e480d0b915d99e968b862c90",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/widget-manifest.d.ts",
      "gitMode": "100644",
      "git": "de9713f4975d2961bee471c66079f72b868cc59d",
      "bytes": 2541,
      "sha256": "5fa2f4a12662d8553d6b9464ae5a151f8d93ba302b614cab6f2c2b2f12026d9b",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/widget-manifest.schema.json",
      "gitMode": "100644",
      "git": "35a38573d8a0f30b8719037d1a5e9e6f9140700b",
      "bytes": 15906,
      "sha256": "75df98948cbaff7eb4e2f82466ea63dc0fecf139b80c03e3f8ee7f3573fb6af5",
      "overlay": false,
      "preimage": null
    },
    {
      "path": "Scripts/MiniApps/test-native-presentations.mjs",
      "gitMode": "100644",
      "git": "1fbbfc75093fc98597990ab823543540f73468cf",
      "bytes": 12204,
      "sha256": "ae87ca8277e7c65e61e0c91bda06062f1a5fa9e1009645acdb81328893accff7",
      "overlay": true,
      "preimage": {
        "git": "f04def9a0bcc2c8e5cda0fc76a5a89a645e2a644",
        "bytes": 8911,
        "sha256": "e2eb617fcecdb7b0d0dee8b7dec10c287c23f7d38fb0d765c458f2a35dda1fd7"
      }
    },
    {
      "path": "Scripts/MiniApps/Tests/scriptwidget-services.test.mjs",
      "gitMode": "100644",
      "git": "8a68e916d47de9bc6fa70b1fbd6333a0a6ebf667",
      "bytes": 27819,
      "sha256": "f5c425423d8bb8d7059780d0e7bd0a37739bfabad06eb66f3acd9176c511da9d",
      "overlay": true,
      "preimage": {
        "git": "a3151ae88762a741c8be23ce6fedea7108b50bb2",
        "bytes": 11381,
        "sha256": "9882c74018cdc91e63af507ded72118c77faf755bd434dfa40e3a424e0587044"
      }
    }
  ],
  "sourceDirectories": [
    "",
    "Packages",
    "Packages/HanlinPlatform",
    "Packages/HanlinPlatform/Sources",
    "Packages/HanlinPlatform/Sources/HanlinScriptExtensions",
    "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/Resources",
    "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget",
    "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original",
    "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component",
    "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes",
    "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Animation",
    "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Debug",
    "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Effect",
    "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/General",
    "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Image",
    "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Attributes/Text",
    "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Component/Elements",
    "Packages/HanlinPlatform/Sources/HanlinScriptExtensions/ScriptWidget/Original/Util",
    "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal",
    "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original",
    "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common",
    "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Plugin",
    "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget",
    "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/API",
    "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/Component",
    "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Widget/Runtime",
    "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Resources",
    "Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Resources/support.bundle",
    "Packages/HanlinPlatform/Sources/HanlinWidgetCompiler",
    "Packages/HanlinPlatform/Sources/HanlinWidgetCompiler/Resources",
    "Scripts",
    "Scripts/Expo",
    "Scripts/Expo/miniapps",
    "Scripts/Expo/miniapps/modular-text-search",
    "Scripts/Expo/miniapps/modular-text-search/native",
    "Scripts/Expo/miniapps/modular-text-search/native/src",
    "Scripts/Expo/miniapps/modular-text-search/native/src/engines",
    "Scripts/Expo/miniapps/modular-text-search/native/src/engines/sefaria",
    "Scripts/Expo/miniapps/modular-text-search/native/src/intent",
    "Scripts/Expo/miniapps/modular-text-search/native/src/logic",
    "Scripts/MiniApps",
    "Scripts/MiniApps/Tests",
    "Scripts/MiniApps/scriptwidget",
    "Scripts/MiniApps/scriptwidget/upstream",
    "docs",
    "docs/miniapp-sdk"
  ],
  "sourceTotals": {
    "paths": 157,
    "receivingBytes": 7558006,
    "overlayBeforeBytes": 97212,
    "overlayAfterBytes": 134190,
    "overlayDeltaBytes": 36978,
    "candidateBytes": 7594984,
    "unchangedRows": 149,
    "overlays": 8,
    "directGeneratorPaths": 56,
    "directGeneratorBytes": 940697
  },
  "commands": [
    {
      "phase": "generate",
      "cwd": "source",
      "argv": [
        "/usr/local/bin/node",
        "Scripts/MiniApps/generate-scriptwidget-service-types.mjs"
      ],
      "allowedSourceWrites": [
        "Scripts/MiniApps/scriptwidget/original-api.d.ts",
        "Scripts/MiniApps/scriptwidget/native-api.json"
      ]
    },
    {
      "phase": "check",
      "cwd": "source",
      "argv": [
        "/usr/local/bin/node",
        "Scripts/MiniApps/generate-scriptwidget-service-types.mjs",
        "--check"
      ],
      "allowedSourceWrites": []
    },
    {
      "phase": "strict",
      "cwd": "source",
      "argv": [
        "/usr/local/bin/node",
        "--test",
        "Scripts/MiniApps/Tests/scriptwidget-services.test.mjs"
      ],
      "topLevelDeclarations": 16,
      "actualOutcomes": null,
      "allowedSourceWrites": [],
      "originalTempPrefixes": [
        "scriptwidget-native-types-",
        "scriptwidget-api-drift-",
        "scriptwidget-action-types-",
        "scriptwidget-action-drift-",
        "scriptwidget-surface-drift-",
        "scriptwidget-optional-result-drift-",
        "scriptwidget-settings-drift-"
      ]
    },
    {
      "phase": "compiler-jsvm",
      "cwd": "source",
      "argv": [
        "/usr/local/bin/node",
        "--test",
        "Scripts/MiniApps/test-native-presentations.mjs"
      ],
      "topLevelDeclarations": 9,
      "actualOutcomes": null,
      "allowedSourceWrites": [],
      "tempFileCallsInWholeSource": []
    }
  ],
  "expectedSourceDeclarations": {
    "strictTopLevel": 16,
    "strictNested": 14,
    "strictExpanded": 30,
    "compilerJSVM": 9,
    "strictActualTAP": null,
    "compilerActualTAP": null,
    "acceptance": "Exit-zero plus custody is command completion only. Root must verify the complete original TAP logs: every source-declared name/expanded case, no skipped/todo/cancelled/fail/missing cases; no partial or zero-count report is test acceptance."
  },
  "allowedGenerationOutputs": [
    {
      "path": "Scripts/MiniApps/scriptwidget/original-api.d.ts",
      "before": {
        "git": "fb1805eace0ae57e3f32d68ff27bb47c50c62f60",
        "bytes": 21160,
        "sha256": "a934caa95793a2411f7504c38663b08ae3f92b6588c39dc97f95fdbbcb19a03d"
      },
      "expectedAfter": null
    },
    {
      "path": "Scripts/MiniApps/scriptwidget/native-api.json",
      "before": {
        "git": "5ce107ff9171767cc20fb46d05da6dda05b20003",
        "bytes": 73769,
        "sha256": "3a58fc8f598f4eb0af25ac6b7aedd94c2e257e4e517a6c09516408306f43512d"
      },
      "expectedAfter": null
    }
  ],
  "originalTempPrefixes": [
    "scriptwidget-native-types-",
    "scriptwidget-api-drift-",
    "scriptwidget-action-types-",
    "scriptwidget-action-drift-",
    "scriptwidget-surface-drift-",
    "scriptwidget-optional-result-drift-",
    "scriptwidget-settings-drift-"
  ],
  "originalCompiler": {
    "root": "/mnt/development/projects/worktrees/hanlin-share-reachability-pr68-uid999-3be487f3-01/toolchain-typescript6-20261213-01",
    "wrapper": "node_modules/typescript/lib/typescript.js",
    "wrapperGit": "5128c03b4d33cd8005b7e10f5a1d2fc6787553be",
    "wrapperSHA256": "d3f3cd2b04b7f466f4484df921b744223f7bd1f3e353ec9110bdf52695b983d5",
    "realCompiler": "node_modules/@typescript/old/lib/typescript.js",
    "realCompilerGit": "3ba0ce46aad370919b20e29429b3bc72011151a2",
    "realCompilerSHA256": "569177652966bd528c319171c7dd22860dbf72bde116cbc4f644f1d02bb12e39",
    "freshAcceptanceGit": "31f1768c9619614ac9d1de3d428d473a97a7631d",
    "tupleClosureGit": "8ec4f8f2ba9cdf9e9cca4fbff9f2b945c84350da",
    "tupleClosureSHA256": "96f16cb8db0d6c6c73b90f13c5edd0a750fffe2195f9cfc2baf9778d197d27ff",
    "initialFailureGit": "f2baa652551f5d3c8260f5a23b4f92b6ff7725ab",
    "fileCount": 151,
    "directoryCount": 20,
    "symlinkCount": 3,
    "atimeExcluded": true,
    "rawLargeIntegerTokens": "Preserve the complete original raw JSON body. Python json.loads retains exact integer values; do not reserialize through JS Number.",
    "writesAllowed": []
  },
  "node": {
    "bytes": 126816376,
    "gid": 1001,
    "mode": "0o755",
    "name": "node",
    "path": "/usr/local/bin/node",
    "resolved": "/opt/nodejs/bin/node",
    "sha256": "67ca5783febb8bf85736c79fcdd92c8d6d465a0eb2a082672bcdfa76a506751c",
    "uid": 1001,
    "gitBinaryIdentity": null,
    "originalToolEnvironmentGit": "7ce9a07c3ada415ffcae4bce5a973cb738b051a6",
    "versionAttributedToOriginalReceipt": "v24.22.0",
    "currentPhysicalMatch": null
  },
  "explicitEnvironment": {
    "HANLIN_AUTHORING_TYPESCRIPT": "/mnt/development/projects/worktrees/hanlin-share-reachability-pr68-uid999-3be487f3-01/toolchain-typescript6-20261213-01/node_modules/typescript/lib/typescript.js",
    "TMPDIR": "ROOT/tmp",
    "XDG_CACHE_HOME": "ROOT/xdg-cache",
    "XDG_CONFIG_HOME": "ROOT/xdg-config",
    "CI": "true"
  },
  "environmentRefusals": [
    "NODE_OPTIONS",
    "NODE_PATH",
    "NODE_COMPILE_CACHE",
    "NODE_V8_COVERAGE"
  ],
  "HOMEReassigned": false,
  "noNpmInstall": true,
  "noGitCheckoutOrIndexClaim": true,
  "networkDuringOriginalGenerationAndTests": "None explicitly invoked by the original selected sources; no OS network sandbox is claimed.",
  "materialization": {
    "kind": "NEW_CUSTODY_WRAPPER_NOT_ORIGINAL_PRODUCT_PRODUCER",
    "patternReceiptGit": "4c561f0fc42b47915ab604b715f63ecf247e0a3a",
    "transport": "One exact gh api Git-blob read per unique pinned source/dependency; explicit authorized network materialization, no old checkout/fetch/ref/contact.",
    "freshNamespaceOnly": true,
    "filesMode": "0o600 (all source Git modes100644 are recorded separately)",
    "directoriesPrivate": true,
    "overwrite": false,
    "partialFailure": "Retain created namespace, raw bounded command logs, source bytes already written, and complete failure receipt. No automatic cleanup, retry or repair.",
    "physicalRoot": null,
    "actualSourceTuples": null,
    "actualNodeTuples": null,
    "actualGHBinary": null
  },
  "proposedBounds": {
    "execution": {
      "donor": "93ee6c9fc41ab26ffafe5a3dbac880c43362465a",
      "RAMBytes": 2147483648,
      "NEWBytes": 2147483648,
      "entryRAMBytes": 10737418240,
      "diskMarginBytes": 4294967296,
      "perCommandSeconds": 180,
      "checkedWholeSeconds": 650,
      "providerSeconds": 720,
      "logBytes": 16777216,
      "receiptReserveBytes": 8388608,
      "hardWholeDeadline": false,
      "hardKernelQuota": false,
      "checkEverySeconds": 0.2,
      "diskCheckEverySeconds": 2,
      "abortTERMSeconds": 5,
      "abortKILLSeconds": 5,
      "directWaitSeconds": 1
    },
    "materialization": {
      "proposedRAMBytes": 268435456,
      "proposedNEWBytes": 67108864,
      "entryRAMBytes": 10737418240,
      "diskMarginBytes": 4294967296,
      "perFetchSeconds": 8,
      "checkedWholeSeconds": 240,
      "providerSeconds": 300,
      "rawResponseMaximumBytes": 8388608,
      "stderrMaximumBytes": 1048576,
      "receiptReserveBytes": 8388608,
      "hardWholeDeadline": false,
      "hardKernelQuota": false
    },
    "admission": "All figures are proposed finite limits, not an allocation or current capacity observation. Root must perform fresh owner/resource admission. Execution NEW includes the materialized namespace and retained fetch evidence, not a fresh zero baseline."
  },
  "actual": {
    "materialization": null,
    "sourceGeneration": null,
    "sourceGenerationCheck": null,
    "strictTests": null,
    "compilerJSVMTests": null,
    "native": null,
    "SQCAdoption": null
  }
}
'''
INPUTS_GIT="84aad90d15c76a9b918a2368a1a59157358e4824"
DEPENDENCIES=json.loads(r'''[{"path":"evidence/SOURCE-CLOSURE.json","git":"0d923fd57312c5dedd0115f15bd3abc84b422a11","bytes":94090,"sha256":"fd1d0f10e4e79bcd2bdf3f41ae4a31b21337ea81dbf069154941ee178fdd7618"},{"path":"evidence/RECEIVING-BINDING.json","git":"711ef1226069e85d1ed346bdf38e79db0a8802f3","bytes":62668,"sha256":"635b554c2755761c065c42ef3ceac66de7ed03de077350bbe69afcaaa71c78f0"},{"path":"evidence/COMPILER-TUPLE-CLOSURE.json","git":"8ec4f8f2ba9cdf9e9cca4fbff9f2b945c84350da","bytes":42526,"sha256":"96f16cb8db0d6c6c73b90f13c5edd0a750fffe2195f9cfc2baf9778d197d27ff"},{"path":"evidence/ORIGINAL-TOOL-ENVIRONMENT.json","git":"7ce9a07c3ada415ffcae4bce5a973cb738b051a6","bytes":3523,"sha256":"9348d88cf2d35f68a270ffaa0e96746a42b5b070f4bf1a3823bf66a9e6de75f2"},{"path":"controllers/run_original_ts.py","git":"0a4d9aaa991ad0145490ad86fe45de938f2ca080","bytes":30123,"sha256":"3363e8c6965f17454399f89e76958bbac5118997c3985f5da57342a673df4af0"}]''')
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(b):return {"bytes":len(b),"git":hashlib.sha1(b"blob "+str(len(b)).encode()+bytes([0])+b).hexdigest(),"sha256":hashlib.sha256(b).hexdigest()}
def filehash(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for chunk in iter(lambda:f.read(1048576),b""):h.update(chunk)
 return h.hexdigest()
def bounded_identity(p,maximum_bytes):
 try:
  s=p.lstat()
  if not stat.S_ISREG(s.st_mode) or p.is_symlink() or s.st_size>maximum_bytes:
   return {"capture":"NONREGULAR_SYMLINK_OR_OVERSIZED_RETAINED","bytes":s.st_size,"mode":oct(stat.S_IMODE(s.st_mode)),"uid":s.st_uid,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns)}
  def stable_tuple(x):return (x.st_dev,x.st_ino,x.st_uid,x.st_gid,x.st_mode,x.st_size,x.st_mtime_ns,x.st_ctime_ns,x.st_blocks)
  fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW)
  with os.fdopen(fd,"rb") as f:
   opened=os.fstat(f.fileno())
   if stable_tuple(opened)!=stable_tuple(s):return {"capture":"CHANGED_BEFORE_OPEN_RETAINED"}
   b=f.read(maximum_bytes+1);after_fd=os.fstat(f.fileno())
  after_path=p.lstat()
  if len(b)>maximum_bytes or len(b)!=s.st_size or stable_tuple(s)!=stable_tuple(after_fd) or stable_tuple(s)!=stable_tuple(after_path):
   return {"capture":"CHANGED_DURING_BOUNDED_READ_OR_OVERSIZED_RETAINED","beforeBytes":s.st_size,"afterBytes":after_path.st_size,"capturedBytes":len(b)}
  return {"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"allocatedBytes":s.st_blocks*512,**digest(b)}
 except (OSError,AssertionError) as exc:return {"capture":"UNAVAILABLE","error":type(exc).__name__+": "+str(exc)}
def create(p,b):
 fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,"wb") as f:f.write(b);f.flush();os.fsync(f.fileno())
def allocated(root):
 total=0;seen=set()
 for parent,dirs,files in os.walk(root,followlinks=False):
  for name in [".",*dirs,*files]:
   p=pathlib.Path(parent) if name=="." else pathlib.Path(parent)/name
   try:s=p.lstat()
   except FileNotFoundError:continue
   key=(s.st_dev,s.st_ino)
   if key not in seen:total+=s.st_blocks*512;seen.add(key)
 return total
def procrows():
 out={}
 for p in pathlib.Path("/proc").iterdir():
  if not p.name.isdigit():continue
  try:
   if p.stat().st_uid!=999:continue
   text=(p/"stat").read_text();right=text.rfind(")");a=text[right+2:].split()
   pid=int(p.name);out[pid]={"pid":pid,"state":a[0],"ppid":int(a[1]),"pgid":int(a[2]),"sid":int(a[3]),"startTicks":int(a[19]),"rssBytes":int(a[21])*os.sysconf("SC_PAGE_SIZE")}
  except (FileNotFoundError,ProcessLookupError,PermissionError,ValueError,IndexError):continue
 return out
OWN=os.getpid();known={}
def family():
 rows=procrows();ids={OWN}
 changed=True
 while changed:
  changed=False
  for pid,x in rows.items():
   if x["ppid"] in ids and pid not in ids:ids.add(pid);changed=True
 for pid,x in rows.items():
  if (pid,x["startTicks"]) in known:ids.add(pid)
 current=[rows[pid] for pid in ids if pid!=OWN and pid in rows]
 for x in current:known[(x["pid"],x["startTicks"])]=x.copy()
 return current
def reap_adopted(main_pid):
 for x in family():
  if x["ppid"]==OWN and x["pid"]!=main_pid and x["state"]=="Z":
   try:os.waitpid(x["pid"],os.WNOHANG)
   except (ChildProcessError,ProcessLookupError):pass
def signal_owned(sig):
 rows=procrows()
 for x in family():
  current=rows.get(x["pid"])
  if current and current["startTicks"]==x["startTicks"] and current["pid"]!=OWN:
   try:os.kill(current["pid"],sig)
   except ProcessLookupError:pass
def process_memory():
 return int(next(x.split()[1] for x in pathlib.Path("/proc/self/status").read_text().splitlines() if x.startswith("VmRSS:")))*1024
def executable_observation(path,expected_resolved,expected_sha,expected_bytes=None):
 p=pathlib.Path(path);rp=p.resolve();assert str(rp)==expected_resolved
 s=rp.stat();assert stat.S_ISREG(s.st_mode) and (expected_bytes is None or s.st_size==expected_bytes)
 sha=filehash(rp);e=rp.stat()
 first=(s.st_dev,s.st_ino,s.st_uid,s.st_gid,s.st_mode,s.st_size,s.st_mtime_ns,s.st_ctime_ns)
 second=(e.st_dev,e.st_ino,e.st_uid,e.st_gid,e.st_mode,e.st_size,e.st_mtime_ns,e.st_ctime_ns)
 assert first==second and str(p.resolve())==str(rp) and sha==expected_sha
 return {"path":str(p),"resolved":str(rp),"dev":s.st_dev,"inode":s.st_ino,"uid":s.st_uid,"gid":s.st_gid,"mode":oct(stat.S_IMODE(s.st_mode)),"bytes":s.st_size,"mtime_ns":str(s.st_mtime_ns),"ctime_ns":str(s.st_ctime_ns),"sha256":sha}
def owned_directory(path):
 assert path.is_dir() and not path.is_symlink() and path.resolve()==path and path.lstat().st_uid==999
def source_inventory():
 rows=[]
 for parent,dirs,files in os.walk(SRC,followlinks=False):
  for name in sorted(dirs+files):
   assert len(rows)<512,"selected source membership cap512"
   p=pathlib.Path(parent)/name;s=p.lstat()
   rows.append({"path":p.relative_to(SRC).as_posix(),"kind":"directory" if stat.S_ISDIR(s.st_mode) else "file" if stat.S_ISREG(s.st_mode) else "other","uid":s.st_uid,"nlink":s.st_nlink,"symlink":stat.S_ISLNK(s.st_mode)})
 return sorted(rows,key=lambda x:x["path"])
def safe_relative(value):
 p=pathlib.PurePosixPath(value)
 assert value and not p.is_absolute() and p.as_posix()==value and all(x not in ("",".","..",".git") for x in p.parts) and "\x00" not in value
 return value
def receipt_parent_is_owned():
 try:
  if not root_created:return False
  for path,key in ((ROOT,"rootIdentity"),(EVID,"evidenceIdentity")):
   value=r.get(key)
   if value is None:return False
   observed=path.lstat()
   if not stat.S_ISDIR(observed.st_mode) or path.is_symlink() or path.resolve()!=path:return False
   if {"dev":observed.st_dev,"inode":observed.st_ino,"uid":observed.st_uid,"gid":observed.st_gid,"mode":oct(stat.S_IMODE(observed.st_mode))}!=value:return False
  return True
 except OSError:return False
def checkpoint(stage):
 assert receipt_parent_is_owned(),"owned namespace identity changed"
 elapsed=time.monotonic()-t0;used=allocated(ROOT);free=shutil.disk_usage(ROOT).free
 current_family=family();rss=process_memory()+sum(x["rssBytes"] for x in current_family)
 r["maximumObservedAllocatedBytes"]=max(r["maximumObservedAllocatedBytes"],used);r["maxSampledControllerAndFamilyRSSBytes"]=max(r["maxSampledControllerAndFamilyRSSBytes"],rss)
 r["resourceCheckpoints"].append({"at":now(),"stage":stage,"elapsedSeconds":elapsed,"allocatedBytes":used,"freeBytes":free,"controllerAndFamilyRSSBytes":rss})
 if elapsed>WHOLE_SECONDS:raise TimeoutError("checked240s materialization budget exceeded")
 if used+RECEIPT_RESERVE>NEW:raise RuntimeError("complete namespace plus receipt reserve exceeds64MiB")
 if free<DISK_MARGIN+RECEIPT_RESERVE:raise RuntimeError("disk margin unavailable")
 if rss>RAM:raise RuntimeError("sampled controller plus family RSS exceeds256MiB")
def closed_log(path,limit,closed):
 if not path.exists():return {"path":str(path),"capture":"MISSING"}
 if not closed:return {"path":str(path),"capture":"RETAINED_WITHOUT_FULL_CAPTURE","bytes":path.lstat().st_size}
 value=bounded_identity(path,limit)
 return {"path":str(path),"capture":"COMPLETE_STABLE" if "capture" not in value else value["capture"],**value}
def read_blob(expected):
 global proc,current
 sha=expected["git"];assert re.fullmatch("[0-9a-f]{40}",sha)
 if sha in payload_cache:
  body=payload_cache[sha];assert digest(body)=={k:expected[k] for k in ("bytes","git","sha256")}
  return body
 checkpoint("before-fetch-"+sha)
 assert not family(),"owned descendant remains before exact blob read"
 assert executable_observation(GH,GH_RESOLVED,GH_SHA256)==gh_before,"gh binary changed"
 stdout=FETCH/(sha+".json");stderr=FETCH/(sha+".stderr")
 assert not stdout.exists() and not stdout.is_symlink() and not stderr.exists() and not stderr.is_symlink()
 proc=None;current={"git":sha,"argv":[str(GH),"api","repos/davidpovarsky/hanlin-ai/git/blobs/"+sha],"started":now(),"returncode":None,"status":"IN_PROGRESS"}
 r["fetches"].append(current);command_start=time.monotonic()
 outfd=os.open(stdout,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
 errfd=os.open(stderr,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
 with os.fdopen(outfd,"wb",buffering=0) as out,os.fdopen(errfd,"wb",buffering=0) as err:
  proc=subprocess.Popen(current["argv"],cwd=ROOT,env=env,stdout=out,stderr=err,start_new_session=True)
  current["directPID"]=proc.pid;last_checkpoint=0
  while True:
   members=family();elapsed=time.monotonic()-command_start
   if "directIdentity" not in current:
    current["directIdentity"]=next((x.copy() for x in members if x["pid"]==proc.pid),None)
    if current["directIdentity"] is None:raise RuntimeError("direct gh birth identity unavailable")
   if stdout.stat().st_size>LOG_LIMIT or stderr.stat().st_size>STDERR_LIMIT:raise RuntimeError("bounded blob-delivery output exceeded")
   if elapsed>WORK_SECONDS:raise TimeoutError("exact blob read exceeded8s")
   if time.monotonic()-t0>WHOLE_SECONDS:raise TimeoutError("checked240s materialization budget reached")
   if elapsed-last_checkpoint>=2 or last_checkpoint==0:checkpoint("fetch-"+sha);last_checkpoint=elapsed
   rc=proc.poll();reap_adopted(proc.pid)
   if rc is not None:current["returncode"]=rc;break
   time.sleep(.2)
  drain_deadline=min(t0+WHOLE_SECONDS,time.monotonic()+10)
  while time.monotonic()<drain_deadline:
   reap_adopted(proc.pid)
   if not family():break
   time.sleep(.2)
  if family():raise RuntimeError("gh returned with descendants retained")
  current["descendantReturnSamples"]=[]
  for _ in range(2):
   reap_adopted(proc.pid);members=family();current["descendantReturnSamples"].append({"at":now(),"members":members})
   if members:raise RuntimeError("gh descendant return sample nonempty")
   time.sleep(.2)
 current["stdout"]=closed_log(stdout,LOG_LIMIT,True);current["stderr"]=closed_log(stderr,STDERR_LIMIT,True)
 assert current["stdout"]["capture"]==current["stderr"]["capture"]=="COMPLETE_STABLE","blob delivery output capture incomplete"
 assert current["returncode"]==0,"exact authorized Git-blob fetch returned nonzero"
 raw=stdout.read_bytes();assert digest(raw)=={k:current["stdout"][k] for k in ("bytes","git","sha256")}
 response=json.loads(raw)
 assert response["sha"]==sha and response["size"]==expected["bytes"] and response["encoding"]=="base64"
 body=base64.b64decode(response["content"].encode("ascii").replace(b"\n",b""),validate=True)
 assert digest(body)=={k:expected[k] for k in ("bytes","git","sha256")},"Git source body identity mismatch"
 assert bounded_identity(stdout,LOG_LIMIT)=={k:v for k,v in current["stdout"].items() if k not in ("path","capture")},"source response changed during decode"
 current["payloadIdentity"]=digest(body);current["status"]="EXACT_BLOB_READ_AND_FAMILY_RETURNED";current["finished"]=now();current["elapsedSeconds"]=time.monotonic()-command_start
 payload_cache[sha]=body;checkpoint("after-fetch-"+sha)
 return body
if sys.flags.optimize!=0:raise SystemExit("normal nonoptimized Python required")
assert os.getuid()==os.geteuid()==999
assert GH_RESOLVED is not None and GH_SHA256 is not None,"Root must qualify actual original gh path/SHA before materialization"
inputs=json.loads(INPUTS_TEXT);assert digest(INPUTS_TEXT.encode())["git"]==INPUTS_GIT
assert inputs["root"]==str(ROOT) and inputs["receivingCommit"]=="d78f6b9e4036246d8172d0d67f856f1cea530802"
assert len(inputs["sourceFiles"])==157 and sum(x["bytes"] for x in inputs["sourceFiles"])==7594984
assert len({x["path"] for x in inputs["sourceFiles"]})==157 and all(x["gitMode"]=="100644" for x in inputs["sourceFiles"])
for item in inputs["sourceFiles"]:safe_relative(item["path"])
for item in DEPENDENCIES:safe_relative(item["path"])
assert set(inputs["sourceDirectories"])=={""}|{parent.as_posix() for item in inputs["sourceFiles"] for parent in pathlib.PurePosixPath(item["path"]).parents if parent.as_posix()!="."}
assert ROOT.parent.is_dir() and not ROOT.parent.is_symlink() and ROOT.parent.resolve()==ROOT.parent and os.access(ROOT.parent,os.W_OK|os.X_OK)
assert not ROOT.exists() and not ROOT.is_symlink(),"proposed root already exists; no overwrite or resume"
mem=int(next(x.split()[1] for x in pathlib.Path("/proc/meminfo").read_text().splitlines() if x.startswith("MemAvailable:")))*1024
free=shutil.disk_usage(ROOT.parent).free;assert mem>=ENTRY_RAM and free>=NEW+DISK_MARGIN
gh_before=executable_observation(GH,GH_RESOLVED,GH_SHA256)
node=inputs["node"];node_before=executable_observation(node["path"],node["resolved"],node["sha256"],node["bytes"])
assert not any(os.environ.get(x) for x in inputs["environmentRefusals"])
libc=ctypes.CDLL(None,use_errno=True);assert libc.prctl(36,1,0,0,0)==0
subreaper=ctypes.c_int(0);assert libc.prctl(37,ctypes.byref(subreaper),0,0,0)==0 and subreaper.value==1
proc=None;current=None;payload_cache={};lockfd=None;lock_acquired=False;root_created=False;t0=time.monotonic()
r={"schema":"hanlin-ts-original157-materialization.v1","status":"IN_PROGRESS","started":now(),"uid":os.getuid(),"euid":os.geteuid(),"sourceCommit":inputs["receivingCommit"],"sourceTree":inputs["receivingTree"],"sourceOverlays":inputs["candidateMapGit"],"sourcePeer":inputs["candidateSourcePeerGit"],"inputsGit":INPUTS_GIT,"receivingBindingGit":inputs["receivingBindingGit"],"controller":{**procrows()[OWN],"subreaper":True,"pythonOptimize":sys.flags.optimize,"pythonVersion":sys.version},"root":str(ROOT),"sourceRoot":str(SRC),"checkoutOrIndexClaim":False,"productProducerExecuted":False,"compilerExecuted":False,"HOMEReassigned":False,"explicitNetworkMaterialization":True,"originalDeliveryPatternReceipt":"4c561f0fc42b47915ab604b715f63ecf247e0a3a","newCustodyWrapper":True,"entry":{"memoryAvailableBytes":mem,"freeBytes":free},"limits":{"proposedRAMBytes":RAM,"proposedNEWBytes":NEW,"entryFloorBytes":ENTRY_RAM,"diskMarginBytes":DISK_MARGIN,"perExactFetchSeconds":WORK_SECONDS,"checkedWholeSeconds":WHOLE_SECONDS,"providerSeconds":300,"hardWholeDeadline":False,"hardKernelQuota":False,"sampledNotContinuousPeak":True,"stdoutLimitBytes":LOG_LIMIT,"stderrLimitBytes":STDERR_LIMIT,"receiptReserveBytes":RECEIPT_RESERVE},"nodeBefore":[node_before],"ghBefore":gh_before,"files":[],"dependencies":[],"fetches":[],"errors":[],"resourceCheckpoints":[],"maximumObservedAllocatedBytes":0,"maxSampledControllerAndFamilyRSSBytes":0,"originalCompilerWritesAllowed":False,"partialFailurePolicy":"Retain all owned files/logs; no cleanup, overwrite, implicit retry or repair."}
try:
 ROOT.mkdir(mode=0o700);root_created=True;owned_directory(ROOT)
 birth=ROOT.lstat();r["rootIdentity"]={"dev":birth.st_dev,"inode":birth.st_ino,"uid":birth.st_uid,"gid":birth.st_gid,"mode":oct(stat.S_IMODE(birth.st_mode))}
 for name in ("source","evidence","controllers","tmp","xdg-cache","xdg-config"):(ROOT/name).mkdir(mode=0o700)
 evidence_birth=EVID.lstat();r["evidenceIdentity"]={"dev":evidence_birth.st_dev,"inode":evidence_birth.st_ino,"uid":evidence_birth.st_uid,"gid":evidence_birth.st_gid,"mode":oct(stat.S_IMODE(evidence_birth.st_mode))}
 FETCH.mkdir(mode=0o700)
 for rel in sorted((x for x in inputs["sourceDirectories"] if x),key=lambda x:(x.count("/"),x)):
  p=SRC/rel;p.mkdir(mode=0o700);owned_directory(p)
 create(EVID/"EXECUTION-INPUTS.json",INPUTS_TEXT.encode())
 lockfd=os.open(EVID/"materialization.lock",os.O_CREAT|os.O_EXCL|os.O_RDWR|os.O_NOFOLLOW,0o600)
 fcntl.flock(lockfd,fcntl.LOCK_EX|fcntl.LOCK_NB);lock_acquired=True
 env=os.environ.copy();env.update({"TMPDIR":str(ROOT/"tmp"),"XDG_CACHE_HOME":str(ROOT/"xdg-cache"),"GH_PROMPT_DISABLED":"1","GH_HOST":"github.com","NO_COLOR":"1"})
 # Existing gh authentication/configuration is read through the current account; no credentials are copied or rewritten.
 r["explicitEnvironment"]={k:env[k] for k in ("TMPDIR","XDG_CACHE_HOME","GH_PROMPT_DISABLED","GH_HOST","NO_COLOR")}
 for expected in DEPENDENCIES:
  body=read_blob(expected);p=ROOT/expected["path"];create(p,body)
  actual=bounded_identity(p,expected["bytes"]);assert "capture" not in actual and {k:actual[k] for k in ("bytes","git","sha256")}=={k:expected[k] for k in ("bytes","git","sha256")}
  r["dependencies"].append({"path":expected["path"],"actual":actual})
 for expected in inputs["sourceFiles"]:
  body=read_blob(expected);p=SRC/expected["path"];create(p,body)
  actual=bounded_identity(p,expected["bytes"]);assert "capture" not in actual and actual["uid"]==999 and actual["mode"]=="0o600"
  assert {k:actual[k] for k in ("bytes","git","sha256")}=={k:expected[k] for k in ("bytes","git","sha256")}
  r["files"].append({"path":expected["path"],"expectedGitMode":expected["gitMode"],"overlay":expected["overlay"],"actual":actual})
  checkpoint("wrote-"+expected["path"])
 r["status"]="MATERIALIZED_PENDING_FINAL_CUSTODY"
except BaseException as exc:
 r["errors"].append(type(exc).__name__+": "+str(exc));r["status"]="MATERIALIZATION_FAILED_OR_CUSTODY_INCOMPLETE"
 if proc is not None:
  try:
   signal_owned(signal.SIGTERM);stop=time.monotonic()+5
   while time.monotonic()<stop:
    proc.poll();reap_adopted(proc.pid)
    if not family():break
    time.sleep(.2)
   if family():
    signal_owned(signal.SIGKILL);stop=time.monotonic()+5
    while time.monotonic()<stop:
     proc.poll();reap_adopted(proc.pid)
     if not family():break
     time.sleep(.2)
   try:
    rc=proc.wait(timeout=1)
    if current is not None:current["returncode"]=rc
   except subprocess.TimeoutExpired:r["errors"].append("direct gh did not return")
  except BaseException as cleanup_exc:r["errors"].append("owned cleanup: "+type(cleanup_exc).__name__+": "+str(cleanup_exc))
finally:
 r["ownLockAcquired"]=lock_acquired;r["ownLockReleased"]=False;r["lockDescriptorClosed"]=False;r["wholeFamilyCurrentlyAbsent"]=False;r["rootCreated"]=root_created
 try:
  try:
   samples=[]
   for _ in range(2):
    if proc is not None:proc.poll();reap_adopted(proc.pid)
    members=family();samples.append({"at":now(),"members":members});time.sleep(.2)
   r["finalDescendantReturnSamples"]=samples;r["remainingOwnedDescendants"]=family()
   r["wholeFamilyCurrentlyAbsent"]=all(not x["members"] for x in samples) and not r["remainingOwnedDescendants"]
   if not r["wholeFamilyCurrentlyAbsent"]:r["errors"].append("owned descendants not proven absent")
  except BaseException as exc:r["errors"].append("process observation: "+type(exc).__name__+": "+str(exc))
  if root_created:
   try:
    assert receipt_parent_is_owned(),"created root/evidence identity changed"
    r["after"]={x["path"]:bounded_identity(SRC/x["path"],x["bytes"]) for x in inputs["sourceFiles"]}
    r["sourceFiles"]=sum("capture" not in x for x in r["after"].values());r["sourceBytes"]=sum(x.get("bytes",0) for x in r["after"].values() if "capture" not in x)
    r["sourceInventory"]=source_inventory();expected_members={**{path:"directory" for path in inputs["sourceDirectories"] if path},**{x["path"]:"file" for x in inputs["sourceFiles"]}}
    r["sourceMembership157Exact"]={x["path"]:x["kind"] for x in r["sourceInventory"]}==expected_members and all(x["uid"]==999 and not x["symlink"] and (x["kind"]!="file" or x["nlink"]==1) for x in r["sourceInventory"])
    r["all157BytesExact"]=all("capture" not in r["after"][x["path"]] and {k:r["after"][x["path"]][k] for k in ("bytes","git","sha256")}=={k:x[k] for k in ("bytes","git","sha256")} for x in inputs["sourceFiles"])
    r["allWrittenSourceTuplesUnchanged"]=all(r["after"][x["path"]]==x["actual"] for x in r["files"])
    r["dependenciesAfter"]={x["path"]:bounded_identity(ROOT/x["path"],x["bytes"]) for x in DEPENDENCIES}
    r["dependenciesExact"]=all("capture" not in r["dependenciesAfter"][x["path"]] and {k:r["dependenciesAfter"][x["path"]][k] for k in ("bytes","git","sha256")}=={k:x[k] for k in ("bytes","git","sha256")} for x in DEPENDENCIES)
    r["inputExact"]=bounded_identity(EVID/"EXECUTION-INPUTS.json",len(INPUTS_TEXT.encode()))["git"]==INPUTS_GIT
    r["nodeAfter"]=[executable_observation(node["path"],node["resolved"],node["sha256"],node["bytes"])];r["ghAfter"]=executable_observation(GH,GH_RESOLVED,GH_SHA256)
    r["toolsPreserved"]=r["nodeAfter"]==r["nodeBefore"] and r["ghAfter"]==r["ghBefore"]
    r["auxiliaryDirectoriesEmpty"]=all(not any((ROOT/name).iterdir()) for name in ("tmp","xdg-cache","xdg-config"))
    end_root=ROOT.lstat();r["rootIdentityAfter"]={"dev":end_root.st_dev,"inode":end_root.st_ino,"uid":end_root.st_uid,"gid":end_root.st_gid,"mode":oct(stat.S_IMODE(end_root.st_mode))}
    assert r["rootIdentityAfter"]==r["rootIdentity"],"creation-time root identity changed"
    for item in r["fetches"]:
     item["stdout"]=closed_log(FETCH/(item["git"]+".json"),LOG_LIMIT,r["wholeFamilyCurrentlyAbsent"])
     item["stderr"]=closed_log(FETCH/(item["git"]+".stderr"),STDERR_LIMIT,r["wholeFamilyCurrentlyAbsent"])
    checkpoint("terminal-before-receipt")
    r["terminalBudgetWithReceiptReservePassed"]=True
   except BaseException as exc:r["errors"].append("final custody: "+type(exc).__name__+": "+str(exc))
 finally:
  try:
   if lock_acquired:fcntl.flock(lockfd,fcntl.LOCK_UN);r["ownLockReleased"]=True
  except BaseException as exc:r["errors"].append("unlock: "+type(exc).__name__+": "+str(exc))
  finally:
   try:
    if lockfd is not None:os.close(lockfd);r["lockDescriptorClosed"]=True
   except BaseException as exc:r["errors"].append("close lock: "+type(exc).__name__+": "+str(exc))
 r["finished"]=now();r["elapsedSeconds"]=time.monotonic()-t0
 if r["elapsedSeconds"]>WHOLE_SECONDS:r["errors"].append("checked240s materialization budget exceeded during closure")
 r["knownProcessIdentities"]=[{"pid":pid,"startTicks":ticks,"last":v} for (pid,ticks),v in known.items()]
 r["controllerReturn"]="REQUIRES_INDEPENDENT_POSTFLIGHT"
 good=(len(r["files"])==157 and len(r["dependencies"])==len(DEPENDENCIES) and r.get("sourceFiles")==157 and r.get("sourceBytes")==7594984 and r.get("sourceMembership157Exact") and r.get("all157BytesExact") and r.get("allWrittenSourceTuplesUnchanged") and r.get("dependenciesExact") and r.get("inputExact") and r.get("toolsPreserved") and r.get("auxiliaryDirectoriesEmpty") and r.get("terminalBudgetWithReceiptReservePassed") and r["wholeFamilyCurrentlyAbsent"] and r["ownLockAcquired"] and r["ownLockReleased"] and r["lockDescriptorClosed"] and not r["errors"] and all(x.get("status")=="EXACT_BLOB_READ_AND_FAMILY_RETURNED" and x["stdout"].get("capture")==x["stderr"].get("capture")=="COMPLETE_STABLE" for x in r["fetches"]))
 r["status"]="MATERIALIZED_EXACT157_ORIGINAL_PRODUCER_NOT_RUN" if good else "MATERIALIZATION_FAILED_OR_CUSTODY_INCOMPLETE"
 body=(json.dumps(r,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
 if len(body)>RECEIPT_RESERVE or not receipt_parent_is_owned():
  print(json.dumps({"status":"RECEIPT_UNAVAILABLE_CUSTODY_INCOMPLETE","receiptBytes":len(body),"receiptWritten":False,"rootCreated":root_created,"controller":r["controller"],"knownProcessIdentityCount":len(known),"wholeFamilyCurrentlyAbsent":r["wholeFamilyCurrentlyAbsent"],"ownLockReleased":r["ownLockReleased"],"lockDescriptorClosed":r["lockDescriptorClosed"],"errors":r["errors"]},ensure_ascii=False));raise SystemExit(1)
 create(RESULT,body)
 print(json.dumps({"receiptPath":str(RESULT),"receiptIdentity":digest(body),"status":r["status"],"controller":r["controller"],"sourceFiles":r.get("sourceFiles"),"sourceBytes":r.get("sourceBytes"),"fetchedUniqueBlobs":len(r["fetches"]),"elapsedSeconds":r["elapsedSeconds"],"familyAbsent":r["wholeFamilyCurrentlyAbsent"],"maxSampledControllerAndFamilyRSSBytes":r["maxSampledControllerAndFamilyRSSBytes"],"maximumObservedAllocatedBytes":r["maximumObservedAllocatedBytes"],"errors":r["errors"]},ensure_ascii=False))
if r["status"]!="MATERIALIZED_EXACT157_ORIGINAL_PRODUCER_NOT_RUN":raise SystemExit(1)
