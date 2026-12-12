// Grocery list: a ready catalogue of common kitchen items, a list with
// free-text quantities ("½ కేజీ", "200 గ్రా", "1 చిన్న ప్యాకెట్"), a WhatsApp
// message, and the shop's amount added later. Pure Dart, unit tested.

import 'dart:convert';

import 'models.dart' show ymd;

/// Units for the quick quantity buttons. The user can always type their own.
enum GUnit { kg, g, l, pkt, pc }

const _unitWord = {
  GUnit.kg: {'en': 'kg', 'te': 'కేజీ', 'hi': 'किलो'},
  GUnit.g: {'en': 'g', 'te': 'గ్రా', 'hi': 'ग्राम'},
  GUnit.l: {'en': 'L', 'te': 'లీటర్', 'hi': 'लीटर'},
  GUnit.pkt: {'en': 'packet', 'te': 'ప్యాకెట్', 'hi': 'पैकेट'},
  GUnit.pc: {'en': '', 'te': '', 'hi': ''},
};

const _unitAmounts = {
  GUnit.kg: ['¼', '½', '1', '2', '5', '10'],
  GUnit.g: ['50', '100', '200', '250', '500'],
  GUnit.l: ['½', '1', '2', '5'],
  GUnit.pkt: ['1', '2', '3', '4', '5'],
  GUnit.pc: ['1', '2', '3', '4', '6', '12'],
};

/// The quick quantity buttons for an item, in the app language.
List<String> quickQtys(GUnit u, String lang) {
  final w = _unitWord[u]![lang] ?? _unitWord[u]!['en']!;
  return [for (final a in _unitAmounts[u]!) w.isEmpty ? a : '$a $w'];
}

class GroceryCat {
  const GroceryCat(this.key, this.emoji, this.names);
  final String key;
  final String emoji;
  final Map<String, String> names;
  String name(String lang) => names[lang] ?? names['en']!;
}

const groceryCats = [
  GroceryCat('dal', '🫘', {'en': 'Dals', 'te': 'పప్పులు', 'hi': 'दालें'}),
  GroceryCat('grain', '🌾', {'en': 'Rice & flour', 'te': 'బియ్యం, పిండి', 'hi': 'चावल, आटा'}),
  GroceryCat('oil', '🫗', {'en': 'Oil & ghee', 'te': 'నూనె, నెయ్యి', 'hi': 'तेल, घी'}),
  GroceryCat('spice', '🌶️', {'en': 'Masala', 'te': 'మసాలా, పోపు', 'hi': 'मसाले'}),
  GroceryCat('tea', '☕', {'en': 'Tea, sugar', 'te': 'టీ, చక్కెర', 'hi': 'चाय, चीनी'}),
  GroceryCat('other', '🧺', {'en': 'Others', 'te': 'ఇతరాలు', 'hi': 'और सामान'}),
  GroceryCat('dairy', '🥛', {'en': 'Milk & curd', 'te': 'పాలు, పెరుగు', 'hi': 'दूध, दही'}),
  // The vegetable list (a separate list: bought more often, at another shop).
  GroceryCat('veg', '🥕', {'en': 'Vegetables', 'te': 'కూరగాయలు', 'hi': 'सब्ज़ियाँ'}),
  GroceryCat('leafy', '🥬', {'en': 'Leafy greens', 'te': 'ఆకుకూరలు', 'hi': 'हरी पत्तेदार'}),
  GroceryCat('fruit', '🍎', {'en': 'Fruits', 'te': 'పండ్లు', 'hi': 'फल'}),
  GroceryCat('clean', '🧼', {'en': 'Soap & home', 'te': 'సబ్బులు, ఇంటి సామాను', 'hi': 'साबुन, घर का सामान'}),
];

class GroceryItem {
  const GroceryItem(this.key, this.cat, this.emoji, this.unit, this.names);
  final String key;
  final String cat;
  final String emoji;
  final GUnit unit;
  final Map<String, String> names;
  String name(String lang) => names[lang] ?? names['en']!;
}

GroceryItem _i(String key, String cat, String emoji, GUnit u, String en, String te, String hi) =>
    GroceryItem(key, cat, emoji, u, {'en': en, 'te': te, 'hi': hi});

/// About 100 common items for an Indian home.
final groceryCatalogue = <GroceryItem>[
  // Dals
  _i('toor', 'dal', '🫘', GUnit.kg, 'Toor dal', 'కందిపప్పు', 'अरहर दाल'),
  _i('moong', 'dal', '🫘', GUnit.kg, 'Moong dal', 'పెసరపప్పు', 'मूंग दाल'),
  _i('urad', 'dal', '🫘', GUnit.kg, 'Urad dal', 'మినప్పప్పు', 'उड़द दाल'),
  _i('chana_dal', 'dal', '🫘', GUnit.kg, 'Chana dal', 'శనగపప్పు', 'चना दाल'),
  _i('masoor', 'dal', '🫘', GUnit.kg, 'Masoor dal', 'ఎర్ర కందిపప్పు', 'मसूर दाल'),
  _i('putnalu', 'dal', '🫘', GUnit.g, 'Roasted gram', 'పుట్నాలపప్పు', 'भुना चना'),
  _i('peanuts', 'dal', '🥜', GUnit.g, 'Peanuts', 'పల్లీలు', 'मूंगफली'),
  _i('lobia', 'dal', '🫘', GUnit.g, 'Lobia', 'బొబ్బర్లు', 'लोबिया'),
  _i('rajma', 'dal', '🫘', GUnit.g, 'Rajma', 'రాజ్మా', 'राजमा'),
  _i('kabuli', 'dal', '🫘', GUnit.g, 'Kabuli chana', 'కాబూలీ శనగలు', 'काबुली चना'),
  // Rice and flour
  _i('rice', 'grain', '🍚', GUnit.kg, 'Rice', 'బియ్యం', 'चावल'),
  _i('idli_rava', 'grain', '🍚', GUnit.kg, 'Idli rava', 'ఇడ్లీ రవ్వ', 'इडली रवा'),
  _i('sooji', 'grain', '🌾', GUnit.kg, 'Sooji (rava)', 'బొంబాయి రవ్వ', 'सूजी'),
  _i('atta', 'grain', '🌾', GUnit.kg, 'Wheat atta', 'గోధుమ పిండి', 'आटा'),
  _i('maida', 'grain', '🌾', GUnit.kg, 'Maida', 'మైదా', 'मैदा'),
  _i('besan', 'grain', '🌾', GUnit.kg, 'Besan', 'శనగపిండి', 'बेसन'),
  _i('rice_flour', 'grain', '🌾', GUnit.kg, 'Rice flour', 'బియ్యప్పిండి', 'चावल का आटा'),
  _i('poha', 'grain', '🍚', GUnit.kg, 'Poha', 'అటుకులు', 'पोहा'),
  _i('semiya', 'grain', '🍜', GUnit.pkt, 'Vermicelli', 'సేమియా', 'सेवई'),
  // Oil and ghee
  _i('sunflower', 'oil', '🫗', GUnit.l, 'Sunflower oil', 'సన్‌ఫ్లవర్ నూనె', 'सूरजमुखी तेल'),
  _i('groundnut_oil', 'oil', '🫗', GUnit.l, 'Groundnut oil', 'వేరుశనగ నూనె', 'मूंगफली तेल'),
  _i('sesame_oil', 'oil', '🫗', GUnit.l, 'Sesame oil', 'నువ్వుల నూనె', 'तिल का तेल'),
  _i('ghee', 'oil', '🧈', GUnit.g, 'Ghee', 'నెయ్యి', 'घी'),
  // Masala
  _i('salt', 'spice', '🧂', GUnit.kg, 'Salt', 'ఉప్పు', 'नमक'),
  _i('chilli_powder', 'spice', '🌶️', GUnit.g, 'Chilli powder', 'కారం', 'लाल मिर्च पाउडर'),
  _i('turmeric', 'spice', '🟡', GUnit.g, 'Turmeric', 'పసుపు', 'हल्दी'),
  _i('dhania', 'spice', '🌿', GUnit.g, 'Coriander powder', 'ధనియాల పొడి', 'धनिया पाउडर'),
  _i('jeera', 'spice', '🌿', GUnit.g, 'Jeera', 'జీలకర్ర', 'जीरा'),
  _i('mustard', 'spice', '⚫', GUnit.g, 'Mustard seeds', 'ఆవాలు', 'राई'),
  _i('methi', 'spice', '🟤', GUnit.g, 'Methi seeds', 'మెంతులు', 'मेथी'),
  _i('pepper', 'spice', '⚫', GUnit.g, 'Pepper', 'మిరియాలు', 'काली मिर्च'),
  _i('red_chilli', 'spice', '🌶️', GUnit.g, 'Dry red chillies', 'ఎండుమిర్చి', 'सूखी लाल मिर्च'),
  _i('tamarind', 'spice', '🟤', GUnit.g, 'Tamarind', 'చింతపండు', 'इमली'),
  _i('hing', 'spice', '🫙', GUnit.pc, 'Hing', 'ఇంగువ', 'हींग'),
  _i('garam_masala', 'spice', '🫙', GUnit.pkt, 'Garam masala', 'గరం మసాలా', 'गरम मसाला'),
  _i('cloves', 'spice', '🌰', GUnit.g, 'Cloves', 'లవంగాలు', 'लौंग'),
  _i('elaichi', 'spice', '🌰', GUnit.g, 'Cardamom', 'యాలకులు', 'इलायची'),
  _i('jaggery', 'spice', '🟫', GUnit.kg, 'Jaggery', 'బెల్లం', 'गुड़'),
  // Tea, sugar
  _i('sugar', 'tea', '🍬', GUnit.kg, 'Sugar', 'చక్కెర', 'चीनी'),
  _i('tea', 'tea', '🍵', GUnit.g, 'Tea powder', 'టీ పొడి', 'चाय पत्ती'),
  _i('coffee', 'tea', '☕', GUnit.g, 'Coffee powder', 'కాఫీ పొడి', 'कॉफ़ी पाउडर'),
  _i('biscuits', 'tea', '🍪', GUnit.pkt, 'Biscuits', 'బిస్కెట్లు', 'बिस्कुट'),
  // Others
  _i('onion', 'other', '🧅', GUnit.kg, 'Onions', 'ఉల్లిపాయలు', 'प्याज'),
  _i('garlic', 'other', '🧄', GUnit.g, 'Garlic', 'వెల్లుల్లి', 'लहसुन'),
  _i('cashew', 'other', '🥜', GUnit.g, 'Cashews', 'జీడిపప్పు', 'काजू'),
  _i('raisins', 'other', '🍇', GUnit.g, 'Raisins', 'కిస్మిస్', 'किशमिश'),
  _i('almonds', 'other', '🌰', GUnit.g, 'Almonds', 'బాదం', 'बादाम'),
  _i('papad', 'other', '🫓', GUnit.pkt, 'Papad', 'అప్పడాలు', 'पापड़'),
  _i('bread', 'other', '🍞', GUnit.pkt, 'Bread', 'బ్రెడ్', 'ब्रेड'),
  _i('eggs', 'other', '🥚', GUnit.pc, 'Eggs', 'గుడ్లు', 'अंडे'),
  _i('sabudana', 'grain', '⚪', GUnit.g, 'Sabudana', 'సగ్గుబియ్యం', 'साबूदाना'),
  _i('ragi', 'grain', '🌾', GUnit.kg, 'Ragi flour', 'రాగి పిండి', 'रागी आटा'),
  _i('jowar', 'grain', '🌾', GUnit.kg, 'Jowar flour', 'జొన్న పిండి', 'ज्वार का आटा'),
  _i('upma_rava', 'grain', '🌾', GUnit.kg, 'Upma rava', 'ఉప్మా రవ్వ', 'उपमा रवा'),
  _i('oats', 'grain', '🥣', GUnit.pkt, 'Oats', 'ఓట్స్', 'ओट्स'),
  _i('coconut_oil', 'oil', '🥥', GUnit.l, 'Coconut oil', 'కొబ్బరి నూనె', 'नारियल तेल'),
  _i('mustard_oil', 'oil', '🫗', GUnit.l, 'Mustard oil', 'ఆవ నూనె', 'सरसों का तेल'),
  _i('ajwain', 'spice', '🌿', GUnit.g, 'Ajwain', 'వాము', 'अजवाइन'),
  _i('saunf', 'spice', '🌿', GUnit.g, 'Saunf', 'సోంపు', 'सौंफ'),
  _i('cinnamon', 'spice', '🪵', GUnit.g, 'Cinnamon', 'దాల్చిన చెక్క', 'दालचीनी'),
  _i('bay_leaf', 'spice', '🍃', GUnit.pkt, 'Bay leaf', 'బిర్యానీ ఆకు', 'तेज पत्ता'),
  _i('sesame', 'spice', '⚪', GUnit.g, 'Sesame seeds', 'నువ్వులు', 'तिल'),
  _i('dry_coconut', 'spice', '🥥', GUnit.g, 'Dry coconut', 'ఎండు కొబ్బరి', 'सूखा नारियल'),
  _i('sambar_powder', 'spice', '🫙', GUnit.pkt, 'Sambar powder', 'సాంబార్ పొడి', 'सांभर मसाला'),
  _i('rasam_powder', 'spice', '🫙', GUnit.pkt, 'Rasam powder', 'రసం పొడి', 'रसम पाउडर'),
  _i('chicken_masala', 'spice', '🫙', GUnit.pkt, 'Chicken masala', 'చికెన్ మసాలా', 'चिकन मसाला'),
  _i('honey', 'tea', '🍯', GUnit.pc, 'Honey', 'తేనె', 'शहद'),
  _i('horlicks', 'tea', '🥛', GUnit.pc, 'Health drink', 'హార్లిక్స్ / బూస్ట్', 'हॉर्लिक्स / बूस्ट'),
  _i('noodles', 'other', '🍜', GUnit.pkt, 'Noodles', 'నూడుల్స్', 'नूडल्स'),
  _i('ketchup', 'other', '🍅', GUnit.pc, 'Ketchup', 'సాస్', 'सॉस'),
  _i('pickle', 'other', '🫙', GUnit.pc, 'Pickle', 'ఊరగాయ', 'अचार'),
  _i('jam', 'other', '🍓', GUnit.pc, 'Jam', 'జామ్', 'जैम'),
  // Vegetables, milk, fruit
  _i('potato', 'veg', '🥔', GUnit.kg, 'Potatoes', 'బంగాళదుంపలు', 'आलू'),
  _i('tomato', 'veg', '🍅', GUnit.kg, 'Tomatoes', 'టమాటాలు', 'टमाटर'),
  _i('ginger', 'veg', '🫚', GUnit.g, 'Ginger', 'అల్లం', 'अदरक'),
  _i('green_chilli', 'veg', '🌶️', GUnit.g, 'Green chillies', 'పచ్చిమిర్చి', 'हरी मिर्च'),
  _i('coriander', 'leafy', '🌿', GUnit.pc, 'Coriander leaves', 'కొత్తిమీర', 'हरा धनिया'),
  _i('curry_leaves', 'leafy', '🍃', GUnit.pc, 'Curry leaves', 'కరివేపాకు', 'करी पत्ता'),
  _i('lemon', 'veg', '🍋', GUnit.pc, 'Lemons', 'నిమ్మకాయలు', 'नींबू'),
  _i('coconut', 'veg', '🥥', GUnit.pc, 'Coconut', 'కొబ్బరికాయ', 'नारियल'),
  _i('banana', 'fruit', '🍌', GUnit.pc, 'Bananas', 'అరటిపళ్ళు', 'केले'),
  _i('curd', 'dairy', '🥣', GUnit.pkt, 'Curd', 'పెరుగు', 'दही'),
  _i('milk_pkt', 'dairy', '🥛', GUnit.pkt, 'Milk packet', 'పాల ప్యాకెట్', 'दूध का पैकेट'),
  _i('paneer', 'dairy', '🧀', GUnit.g, 'Paneer', 'పన్నీర్', 'पनीर'),
  _i('butter', 'dairy', '🧈', GUnit.g, 'Butter', 'వెన్న', 'मक्खन'),
  _i('brinjal', 'veg', '🍆', GUnit.kg, 'Brinjal', 'వంకాయలు', 'बैंगन'),
  _i('ladies_finger', 'veg', '🫛', GUnit.kg, 'Ladies finger', 'బెండకాయలు', 'भिंडी'),
  _i('beans', 'veg', '🫛', GUnit.kg, 'Beans', 'బీన్స్', 'बीन्स'),
  _i('carrot', 'veg', '🥕', GUnit.kg, 'Carrot', 'క్యారెట్', 'गाजर'),
  _i('cabbage', 'veg', '🥬', GUnit.pc, 'Cabbage', 'క్యాబేజీ', 'पत्ता गोभी'),
  _i('cauliflower', 'veg', '🥦', GUnit.pc, 'Cauliflower', 'కాలీఫ్లవర్', 'फूल गोभी'),
  _i('bottle_gourd', 'veg', '🥒', GUnit.pc, 'Bottle gourd', 'సొరకాయ', 'लौकी'),
  _i('ridge_gourd', 'veg', '🥒', GUnit.kg, 'Ridge gourd', 'బీరకాయలు', 'तोरई'),
  _i('bitter_gourd', 'veg', '🥒', GUnit.kg, 'Bitter gourd', 'కాకరకాయలు', 'करेला'),
  _i('cucumber', 'veg', '🥒', GUnit.kg, 'Cucumber', 'దోసకాయలు', 'खीरा'),
  _i('drumstick', 'veg', '🌿', GUnit.pc, 'Drumsticks', 'మునగకాయలు', 'सहजन'),
  _i('capsicum', 'veg', '🫑', GUnit.g, 'Capsicum', 'క్యాప్సికం', 'शिमला मिर्च'),
  _i('beetroot', 'veg', '🟣', GUnit.kg, 'Beetroot', 'బీట్‌రూట్', 'चुकंदर'),
  _i('raw_banana', 'veg', '🍌', GUnit.pc, 'Raw banana', 'అరటికాయలు', 'कच्चा केला'),
  _i('pumpkin', 'veg', '🎃', GUnit.kg, 'Pumpkin', 'గుమ్మడికాయ', 'कद्दू'),
  _i('sweet_potato', 'veg', '🍠', GUnit.kg, 'Sweet potato', 'చిలగడదుంపలు', 'शकरकंद'),
  _i('colocasia', 'veg', '🥔', GUnit.kg, 'Colocasia', 'చామదుంపలు', 'अरबी'),
  _i('peas', 'veg', '🫛', GUnit.g, 'Green peas', 'పచ్చి బఠాణీ', 'हरी मटर'),
  _i('ivy_gourd', 'veg', '🥒', GUnit.kg, 'Ivy gourd (tindora)', 'దొండకాయలు', 'कुंदरू'),
  _i('cluster_beans', 'veg', '🫛', GUnit.kg, 'Cluster beans', 'గోరుచిక్కుడు', 'ग्वार फली'),
  _i('mushroom', 'veg', '🍄', GUnit.pkt, 'Mushrooms', 'పుట్టగొడుగులు', 'मशरूम'),
  _i('spinach', 'leafy', '🥬', GUnit.pc, 'Spinach', 'పాలకూర', 'पालक'),
  _i('methi_leaves', 'leafy', '🌿', GUnit.pc, 'Methi leaves', 'మెంతికూర', 'मेथी'),
  _i('gongura', 'leafy', '🌿', GUnit.pc, 'Gongura', 'గోంగూర', 'गोंगुरा'),
  _i('thotakura', 'leafy', '🌿', GUnit.pc, 'Amaranth', 'తోటకూర', 'चौलाई'),
  _i('mint', 'leafy', '🌿', GUnit.pc, 'Mint', 'పుదీనా', 'पुदीना'),
  _i('spring_onion', 'leafy', '🧅', GUnit.pc, 'Spring onion', 'ఉల్లికాడలు', 'हरा प्याज'),
  _i('dill', 'leafy', '🌿', GUnit.pc, 'Dill', 'సోయకూర', 'सोआ'),
  _i('apple', 'fruit', '🍎', GUnit.kg, 'Apples', 'ఆపిల్', 'सेब'),
  _i('orange', 'fruit', '🍊', GUnit.kg, 'Oranges', 'కమలాపళ్ళు', 'संतरा'),
  _i('grapes', 'fruit', '🍇', GUnit.kg, 'Grapes', 'ద్రాక్ష', 'अंगूर'),
  _i('papaya', 'fruit', '🍈', GUnit.pc, 'Papaya', 'బొప్పాయి', 'पपीता'),
  _i('pomegranate', 'fruit', '🍎', GUnit.kg, 'Pomegranate', 'దానిమ్మ', 'अनार'),
  _i('guava', 'fruit', '🍐', GUnit.kg, 'Guava', 'జామకాయలు', 'अमरूद'),
  _i('mango', 'fruit', '🥭', GUnit.kg, 'Mangoes', 'మామిడిపళ్ళు', 'आम'),
  _i('watermelon', 'fruit', '🍉', GUnit.pc, 'Watermelon', 'పుచ్చకాయ', 'तरबूज'),
  _i('sapota', 'fruit', '🟤', GUnit.kg, 'Sapota', 'సపోటా', 'चीकू'),
  // Soap and home
  _i('hand_wash', 'clean', '🧴', GUnit.pc, 'Hand wash', 'హ్యాండ్ వాష్', 'हैंड वॉश'),
  _i('toilet_cleaner', 'clean', '🚽', GUnit.pc, 'Toilet cleaner', 'టాయిలెట్ క్లీనర్', 'टॉयलेट क्लीनर'),
  _i('mosquito', 'clean', '🦟', GUnit.pc, 'Mosquito refill', 'దోమల మందు', 'मच्छर की दवा'),
  _i('garbage_bags', 'clean', '🗑️', GUnit.pkt, 'Garbage bags', 'చెత్త కవర్లు', 'कचरे की थैलियाँ'),
  _i('hair_oil', 'clean', '🧴', GUnit.pc, 'Hair oil', 'తలనూనె', 'बालों का तेल'),
  _i('pads', 'clean', '🩹', GUnit.pkt, 'Sanitary pads', 'ప్యాడ్స్', 'पैड'),
  _i('scrubber', 'clean', '🧽', GUnit.pc, 'Scrubber', 'గిన్నెల పీచు', 'बर्तन का स्क्रबर'),
  _i('batteries', 'clean', '🔋', GUnit.pc, 'Batteries', 'బ్యాటరీలు', 'बैटरी'),
  _i('bulb', 'clean', '💡', GUnit.pc, 'Bulb', 'బల్బు', 'बल्ब'),
  _i('bath_soap', 'clean', '🧼', GUnit.pc, 'Bath soap', 'స్నానం సబ్బు', 'नहाने का साबुन'),
  _i('wash_soap', 'clean', '🧼', GUnit.pc, 'Washing soap', 'బట్టల సబ్బు', 'कपड़े धोने का साबुन'),
  _i('detergent', 'clean', '🧺', GUnit.kg, 'Detergent powder', 'బట్టల పౌడర్', 'डिटर्जेंट पाउडर'),
  _i('dish_soap', 'clean', '🍽️', GUnit.pc, 'Dish wash bar', 'గిన్నెల సబ్బు', 'बर्तन धोने का साबुन'),
  _i('toothpaste', 'clean', '🪥', GUnit.pc, 'Toothpaste', 'టూత్‌పేస్ట్', 'टूथपेस्ट'),
  _i('shampoo', 'clean', '🧴', GUnit.pkt, 'Shampoo', 'షాంపూ', 'शैम्पू'),
  _i('agarbatti', 'clean', '🪔', GUnit.pkt, 'Agarbatti', 'అగరుబత్తీలు', 'अगरबत्ती'),
  _i('camphor', 'clean', '🪔', GUnit.pkt, 'Camphor', 'కర్పూరం', 'कपूर'),
  _i('matches', 'clean', '🔥', GUnit.pc, 'Matchbox', 'అగ్గిపెట్టె', 'माचिस'),
  _i('phenyl', 'clean', '🧹', GUnit.l, 'Floor cleaner', 'ఫినాయిల్', 'फिनाइल'),
];

GroceryItem? groceryItemByKey(String key) {
  for (final i in groceryCatalogue) {
    if (i.key == key) return i;
  }
  return null;
}

/// One line on a list. [key] is the catalogue key, or '' for an item the
/// user typed (then [name] is what they typed).
class GroceryLine {
  GroceryLine({this.key = '', this.name = '', required this.qty, this.price = 0});
  final String key;
  final String name;
  String qty;
  double price;

  String label(String lang) => groceryItemByKey(key)?.name(lang) ?? name;
  String get emoji => groceryItemByKey(key)?.emoji ?? '🛒';

  Map<String, Object?> toJson() =>
      {'key': key, 'name': name, 'qty': qty, if (price > 0) 'price': price};

  factory GroceryLine.fromJson(Map<String, dynamic> m) => GroceryLine(
        key: (m['key'] ?? '') as String,
        name: (m['name'] ?? '') as String,
        qty: (m['qty'] ?? '') as String,
        price: ((m['price'] ?? 0) as num).toDouble(),
      );
}

/// Which list: groceries (kirana) or vegetables.
const vegCats = {'veg', 'leafy', 'fruit'};

/// A saved list. [total] is the shop's amount (0 = not added yet).
class GroceryList {
  GroceryList({
    this.id,
    this.kind = 'grocery',
    required this.date,
    required this.lines,
    this.total = 0,
    this.paid = true,
    this.billDate = '',
  });
  int? id;
  /// 'grocery' or 'veg'.
  String kind;
  String date; // yyyy-mm-dd

  bool get isVeg => kind == 'veg';

  /// The categories shown for this kind of list.
  List<GroceryCat> get cats =>
      [for (final c in groceryCats) if (vegCats.contains(c.key) == isVeg) c];
  List<GroceryLine> lines;
  double total;
  bool paid;
  /// When the bill amount was added (yyyy-mm-dd): the month it counts in.
  /// '' until then (the list date is used).
  String billDate;
  String get spendDate => billDate.isNotEmpty ? billDate : date;

  /// The bill amount: the total, or the item prices added up.
  double get amount {
    if (total > 0) return total;
    return lines.fold(0.0, (a, l) => a + l.price);
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'kind': kind,
        'date': date,
        'items': jsonEncode([for (final l in lines) l.toJson()]),
        'total': total,
        'paid': paid ? 1 : 0,
        'bill_date': billDate,
      };

  factory GroceryList.fromMap(Map<String, dynamic> m) => GroceryList(
        id: m['id'] as int?,
        kind: (m['kind'] as String?) ?? 'grocery',
        date: m['date'] as String,
        lines: [
          for (final x in jsonDecode(m['items'] as String) as List)
            GroceryLine.fromJson(x as Map<String, dynamic>)
        ],
        total: ((m['total'] ?? 0) as num).toDouble(),
        paid: (m['paid'] ?? 1) == 1,
        billDate: (m['bill_date'] as String?) ?? '',
      );

  /// A fresh copy dated [day], with no prices ("same as last time").
  GroceryList copyFor(DateTime day) => GroceryList(
        kind: kind,
        date: ymd(day),
        lines: [for (final l in lines) GroceryLine(key: l.key, name: l.name, qty: l.qty)],
      );
}

/// The WhatsApp text, e.g.
///   🛒 సరుకుల లిస్టు · 26 నవం
///   1. కందిపప్పు – 1 కేజీ
/// The list as WhatsApp text: numbered, each with a box to tick (WhatsApp
/// itself has no checkboxes), and how to answer back.
String groceryMessage(GroceryList g, String lang, String title, String dateText) {
  final b = StringBuffer('🛒 $title · $dateText\n');
  var n = 1;
  for (final l in g.lines) {
    b.writeln('☐ ${n++}. ${l.label(lang)} – ${l.qty}');
  }
  if (g.lines.isNotEmpty) b.write('\n${_tickHint[lang] ?? _tickHint['en']!}\n');
  b.write('\n– Homeroll');
  return b.toString();
}

const _tickHint = {
  'en': 'Reply with the numbers you got (e.g. "done 1, 3") or change ☐ to ✅.',
  'te': 'తెచ్చిన వాటి నంబర్లు పంపండి (ఉదా: "అయింది 1, 3") లేదా ☐ ని ✅ గా మార్చండి.',
  'hi': 'जो ले लिया उनके नंबर भेजें (जैसे "हो गया 1, 3") या ☐ को ✅ कर दें।',
};

/// Items the user typed on earlier lists, newest first, so they show up
/// again without typing.
List<String> rememberedItems(List<GroceryList> lists) {
  final seen = <String>{};
  final out = <String>[];
  for (final g in lists) {
    for (final l in g.lines) {
      if (l.key.isEmpty && l.name.trim().isNotEmpty && seen.add(l.name.trim())) {
        out.add(l.name.trim());
      }
    }
  }
  return out;
}

/// Unpaid amount over all lists.
double groceryUnpaid(List<GroceryList> lists) =>
    lists.where((g) => !g.paid).fold(0.0, (a, g) => a + g.amount);

/// What was spent on groceries in [month] (lists dated in that month).
double grocerySpend(List<GroceryList> lists, DateTime month) {
  final key = '${month.year}-${month.month.toString().padLeft(2, '0')}';
  return lists.where((g) => g.spendDate.startsWith(key)).fold(0.0, (a, g) => a + g.amount);
}


/// Other everyday names and English-letter spellings, so a search for
/// "kandi", "panchadara" or "cheeni" finds the item.
const _aliases = {
  'toor': 'kandi pappu kandipappu toor arhar tur తువర్ अरहर तूर',
  'moong': 'pesara pesarapappu moong mung',
  'urad': 'minapa minappappu minapappu urad మినపప్పు',
  'chana_dal': 'senaga senagapappu chana',
  'masoor': 'masoor erra pappu ఎర్ర పప్పు',
  'putnalu': 'putnalu putnala pappu bhuna chana',
  'peanuts': 'pallilu palli verusenaga groundnut moongphali వేరుశనగలు',
  'rice': 'biyyam chawal sona masoori బియ్యము',
  'atta': 'godhuma pindi atta wheat',
  'besan': 'senaga pindi besan gram flour',
  'sooji': 'bombay ravva rava suji sooji',
  'idli_rava': 'idli ravva',
  'poha': 'atukulu poha',
  'semiya': 'semiya sevai vermicelli',
  'sunflower': 'nune oil tel sunflower నూనె तेल',
  'groundnut_oil': 'verusenaga nune palli nune groundnut oil',
  'ghee': 'neyyi ghee ghi',
  'salt': 'uppu namak',
  'chilli_powder': 'karam kaaram mirchi powder lal mirch కారం పొడి',
  'turmeric': 'pasupu haldi',
  'dhania': 'dhaniyalu dhaniya',
  'jeera': 'jeelakarra jeera cumin',
  'mustard': 'avalu rai mustard',
  'methi': 'menthulu methi',
  'pepper': 'miriyalu kali mirch',
  'red_chilli': 'endu mirchi endumirapakayalu',
  'tamarind': 'chintapandu imli',
  'hing': 'inguva hing asafoetida',
  'jaggery': 'bellam gud gur',
  'sugar': 'chakkera panchadara cheeni chini sugar పంచదార',
  'tea': 'tea podi chai patti టీ',
  'coffee': 'coffee podi kapi కాఫీ',
  'onion': 'ullipayalu ullipaya pyaz kanda ఉల్లిగడ్డ',
  'garlic': 'vellulli lahsun',
  'cashew': 'jeedipappu kaju',
  'eggs': 'gudlu ande egg',
  'bath_soap': 'sabbu sabun soap',
  'detergent': 'surf detergent powder సర్ఫ్',
  'dish_soap': 'ginnela sabbu vim bartan',
  'agarbatti': 'agarabatti agarbatti',
  'matches': 'aggipette machis',
  'potato': 'bangaladumpa aloo alu ఆలుగడ్డ',
  'tomato': 'tamata tamatar',
  'ginger': 'allam adrak',
  'green_chilli': 'pachi mirchi hari mirch',
  'coriander': 'kothimeera dhaniya patta',
  'curry_leaves': 'karivepaku kadi patta',
  'lemon': 'nimmakaya nimbu',
  'banana': 'arati pandu kela',
  'curd': 'perugu dahi',
  'milk_pkt': 'paalu palu doodh milk పాలు',
  'sabudana': 'saggubiyyam sabudana',
  'brinjal': 'vankaya baingan',
  'ladies_finger': 'bendakaya bhindi okra',
  'bottle_gourd': 'sorakaya lauki anapakaya',
  'ridge_gourd': 'beerakaya turai',
  'bitter_gourd': 'kakarakaya karela',
  'cucumber': 'dosakaya kheera',
  'drumstick': 'munagakaya',
  'ivy_gourd': 'dondakaya tindora',
  'cluster_beans': 'goruchikkudu gawar',
  'colocasia': 'chamadumpa arbi',
  'spinach': 'palakura palak',
  'methi_leaves': 'menthikura',
  'gongura': 'gongura',
  'thotakura': 'thotakura',
  'mint': 'pudina',
  'orange': 'kamala santra',
  'guava': 'jama amrood',
  'mango': 'mamidi aam',
  'watermelon': 'puchakaya tarbuj',
  'pickle': 'avakaya uragaya achar ఆవకాయ',
  'mosquito': 'good knight all out domala',
};

String _plain(String t) => t
    .toLowerCase()
    .replaceAll(RegExp(r'[\s.,!?।]+'), ' ')
    .trim();

/// All the words an item can be found by: its names in every language and
/// its other names.
List<String> itemWords(GroceryItem i) => [
      ...i.names.values.map(_plain),
      ...(_aliases[i.key] ?? '').split(' ').where((w) => w.length > 1),
    ];

/// Search in any language or in English letters ("kandi", "చక్కెర",
/// "चीनी"). Spaces don't matter.
bool groceryMatches(GroceryItem i, String query) {
  final q = _plain(query).replaceAll(' ', '');
  if (q.isEmpty) return true;
  final all = '${i.names.values.join(' ')} ${_aliases[i.key] ?? ''}'.toLowerCase();
  return all.replaceAll(' ', '').contains(q) ||
      all.split(' ').any((w) => w.startsWith(q));
}

/// What was said, e.g. "కందిపప్పు ఒక కేజీ, నూనె రెండు ప్యాకెట్లు":
/// each item found, with the words after it as its quantity ('' if none).
/// With [qtyFirst] (Hindi: "आधा किलो चीनी") the words BEFORE an item are its
/// quantity.
List<({GroceryItem item, String qty})> parseGrocerySpeech(String text,
    {bool qtyFirst = false}) {
  final t = _plain(text);
  final hits = <({int start, int end, GroceryItem item})>[];
  for (final i in groceryCatalogue) {
    for (final w in itemWords(i)) {
      if (w.length < 2) continue;
      var from = 0;
      while (true) {
        final at = t.indexOf(w, from);
        if (at < 0) break;
        hits.add((start: at, end: at + w.length, item: i));
        from = at + w.length;
      }
    }
  }
  // Longest first, then drop overlaps ("వేరుశనగ నూనె" beats "నూనె").
  hits.sort((a, b) => (b.end - b.start).compareTo(a.end - a.start));
  final kept = <({int start, int end, GroceryItem item})>[];
  for (final h in hits) {
    if (kept.every((k) => h.end <= k.start || h.start >= k.end)) kept.add(h);
  }
  kept.sort((a, b) => a.start.compareTo(b.start));
  // "ఒక కేజీ కందిపప్పు": words before the first item mean amount-first.
  if (kept.isNotEmpty &&
      t.substring(0, kept.first.start).split(' ').any((w) => w.isNotEmpty && !_joiners.contains(w))) {
    qtyFirst = true;
  }
  final out = <({GroceryItem item, String qty})>[];
  for (var n = 0; n < kept.length; n++) {
    final String qty;
    if (qtyFirst) {
      final from = n == 0 ? 0 : kept[n - 1].end;
      qty = t
          .substring(from, kept[n].start)
          .split(' ')
          .where((w) => !_joiners.contains(w))
          .join(' ')
          .trim();
    } else {
      final end = n + 1 < kept.length ? kept[n + 1].start : t.length;
      qty = t
          .substring(kept[n].end, end)
          .split(' ')
          .where((w) => !_joiners.contains(w))
          .join(' ')
          .trim();
    }
    if (out.any((o) => o.item.key == kept[n].item.key)) continue;
    out.add((item: kept[n].item, qty: qty));
  }
  return out;
}

const _joiners = {'और', 'aur', 'and', 'మరియు', 'ఇంకా', 'भी', 'కూడా', 'also'};

/// What an item cost on earlier lists (newest first): the last price and
/// the one before it, so the app can say "₹160 last time (was ₹145)".
/// [key] is the catalogue key, or '' with [name] for a typed item.
({double price, String qty, String date, double? before})? priceMemory(
    List<GroceryList> lists,
    {String key = '',
    String name = '',
    int? skipListId}) {
  final found = <({double price, String qty, String date})>[];
  final sorted = [...lists]..sort((a, b) => b.spendDate.compareTo(a.spendDate));
  for (final g in sorted) {
    if (g.id != null && g.id == skipListId) continue;
    for (final l in g.lines) {
      final same = key.isNotEmpty ? l.key == key : (l.key.isEmpty && l.name == name);
      if (same && l.price > 0) {
        found.add((price: l.price, qty: l.qty, date: g.spendDate));
        break;
      }
    }
    if (found.length == 2) break;
  }
  if (found.isEmpty) return null;
  return (
    price: found.first.price,
    qty: found.first.qty,
    date: found.first.date,
    before: found.length > 1 ? found[1].price : null,
  );
}
