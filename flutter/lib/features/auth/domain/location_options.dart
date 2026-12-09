/// The state and district choices on the sign-up form and the Profile tab's edit form.
///
/// KNOWN ISSUE #39 (copied): the lists are hard-coded (AuthScreen.tsx:27-46, ProfileTab.tsx:28-47), and states
/// without a list get the fake district "Central". The PWA keeps two identical copies; Flutter keeps one.
const statesList = [
  'Haryana',
  'Himachal Pradesh',
  'Delhi',
  'Punjab',
  'Rajasthan',
  'Uttar Pradesh',
  'Karnataka',
  'Tamil Nadu',
  'Other',
];

const districtsMap = <String, List<String>>{
  'Haryana': ['Gurugram', 'Faridabad', 'Ambala', 'Karnal', 'Hisar', 'Rohtak', 'Panipat', 'Sonipat'],
  'Himachal Pradesh': ['Solan', 'Shimla', 'Kangra', 'Mandi', 'Kullu', 'Una', 'Hamirpur', 'Sirmaur'],
  'Delhi': ['New Delhi', 'South Delhi', 'North Delhi', 'East Delhi', 'West Delhi'],
  'Punjab': ['Amritsar', 'Ludhiana', 'Jalandhar', 'Patiala', 'Mohali'],
  'Karnataka': ['Bengaluru Urban', 'Mysuru', 'Hubballi-Dharwad', 'Mangaluru', 'Belagavi'],
  'Tamil Nadu': ['Chennai', 'Coimbatore', 'Madurai', 'Tiruchirappalli', 'Salem'],
};

/// The districts offered for [state]: its list, or the fake "Central" (KNOWN ISSUE #39, copied).
List<String> districtsFor(String state) => districtsMap[state] ?? const ['Central'];
