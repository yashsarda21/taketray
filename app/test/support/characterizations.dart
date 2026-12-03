// The recorded lines run past 80 characters.
// ignore_for_file: lines_longer_than_80_chars

// What the real screens read and how they sit, recorded (with
// `--dart-define=CAPTURE=true`, see `expectCharacter`) on the code as it was
// before the practice guide's lit controls were added (D-220). The
// characterization tests compare the screens to these, so a lit control that
// changed a real screen's layout or what TalkBack hears would fail them.
// One record per line: bounds, then each named node as
// "label|value|flags|scroll children|actions|bounds".

const List<String> navPillBefore = <String>[
  'bounds Rect.fromLTRB(0.0, 526.0, 800.0, 600.0)',
  'Reels||button=true enabled=none toggled=none selected=isTrue header=false hidden=false live=false|children=null|1|26.0,532.0,246.7,52.0',
  'To tag, 7 clips||button=true enabled=none toggled=none selected=isFalse header=false hidden=false live=false|children=null|1|276.7,532.0,246.7,52.0',
  'Settings||button=true enabled=none toggled=none selected=isFalse header=false hidden=false live=false|children=null|1|527.3,532.0,246.7,52.0',
];

const List<String> shootingCardOffBefore = <String>[
  'bounds Rect.fromLTRB(16.0, 4.0, 344.0, 72.0)',
  'Shooting mode, off||button=false enabled=none toggled=none selected=none header=false hidden=false live=false|children=null|0|16.0,4.0,328.0,68.0',
  'Shooting mode||button=false enabled=none toggled=none selected=none header=false hidden=false live=false|children=null|0|80.0,18.0,120.5,24.0',
  'Off · turn it on before you film||button=false enabled=none toggled=none selected=none header=false hidden=false live=false|children=null|0|80.0,42.0,175.0,16.0',
  'Shooting mode||button=false enabled=isTrue toggled=isFalse selected=none header=false hidden=false live=false|children=null|1|286.0,14.0,52.0,48.0',
];

const List<String> londonFoodCardBefore = <String>[
  'bounds Rect.fromLTRB(16.0, 294.0, 174.0, 568.7)',
  'London Food. Collecting. 3 clips||button=true enabled=isTrue toggled=none selected=none header=false hidden=false live=false|children=null|1|16.0,294.0,158.0,274.7',
];

const List<String> day1VlogCardBefore = <String>[
  'bounds Rect.fromLTRB(186.0, 294.0, 344.0, 568.7)',
  'Day 1 Vlog. Ready to edit. 1 clip||button=true enabled=isTrue toggled=none selected=none header=false hidden=false live=false|children=null|1|186.0,294.0,158.0,274.7',
];

const List<String> startTaggingBefore = <String>[
  'bounds Rect.fromLTRB(181.8, 658.0, 344.0, 710.0)',
  'Start tagging||button=true enabled=isTrue toggled=none selected=none header=false hidden=false live=false|children=null|1|181.8,658.0,162.2,52.0',
];

const List<String> editVideoBefore = <String>[
  'bounds Rect.fromLTRB(203.5, 658.0, 344.0, 710.0)',
  'Edit video||button=true enabled=isTrue toggled=none selected=none header=false hidden=false live=false|children=null|1|203.5,658.0,140.5,52.0',
];

const List<String> tagPlayerChipsBefore = <String>[
  'bounds Rect.fromLTRB(12.0, 724.0, 176.0, 778.0)',
  'Add to Goa, 0 clips||button=true enabled=isTrue toggled=none selected=none header=false hidden=false live=false|children=null|3|12.0,724.0,164.0,54.0',
  'bounds Rect.fromLTRB(184.0, 662.0, 348.0, 716.0)',
  'Add to London, 0 clips||button=true enabled=isTrue toggled=none selected=none header=false hidden=false live=false|children=null|3|184.0,662.0,164.0,54.0',
  'bounds Rect.fromLTRB(12.0, 662.0, 176.0, 716.0)',
  'Add to Paris, 0 clips||button=true enabled=isTrue toggled=none selected=none header=false hidden=false live=false|children=null|3|12.0,662.0,164.0,54.0',
];

const List<String> tagPlayerSkipBefore = <String>[
  'bounds Rect.fromLTRB(284.0, 378.0, 348.0, 442.0)',
  'Skip this clip||button=true enabled=isTrue toggled=none selected=none header=false hidden=false live=false|children=null|1|284.0,378.0,64.0,64.0',
];

const List<String> seeReelsBefore = <String>[
  'bounds Rect.fromLTRB(97.5, 496.0, 262.5, 552.0)',
  'See your reels||button=true enabled=isTrue toggled=none selected=none header=false hidden=false live=false|children=null|4194305|97.5,496.0,165.0,56.0',
];

const List<String> editorSheetBefore = <String>[
  'bounds Rect.fromLTRB(0.0, 340.0, 360.0, 800.0)',
  'Edit all 2 clips in…||button=false enabled=none toggled=none selected=none header=true hidden=false live=false|children=null|0|32.0,372.0,296.0,28.0',
  '||button=false enabled=none toggled=none selected=none header=false hidden=false live=false|children=6|0|8.0,412.0,344.0,380.0',
  '0:08 · in shooting order||button=false enabled=none toggled=none selected=none header=false hidden=false live=false|children=null|0|8.0,412.0,344.0,20.0',
  'Choose clips instead||button=true enabled=isTrue toggled=none selected=none header=false hidden=false live=false|children=null|4194305|20.0,436.0,188.2,48.0',
  'CapCut\nGets your original clips||button=true enabled=none toggled=none selected=none header=false hidden=false live=false|children=null|4194305|8.0,484.0,344.0,72.0',
  'Instagram Edits\nGets your original clips||button=true enabled=none toggled=none selected=none header=false hidden=false live=false|children=null|4194305|8.0,556.0,344.0,72.0',
  'VN\nMakes temporary copies · 900 MB||button=true enabled=none toggled=none selected=none header=false hidden=false live=false|children=null|4194305|8.0,628.0,344.0,80.0',
  "Other app…\nOpens Android's share menu||button=true enabled=none toggled=none selected=none header=false hidden=false live=false|children=null|4194305|8.0,708.0,344.0,72.0",
];
