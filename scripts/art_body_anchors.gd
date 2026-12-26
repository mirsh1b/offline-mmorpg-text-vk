extends RefCounted
## Explicit source-pixel coordinates: width, height, body center X, scalp top, boot sole baseline,
## head center X, content crop left/top/right/bottom. Only negligible alpha fringe is trimmed.
## New original outfits (never wings or staff extents) retain their actual body anchors.
## Optional eleventh value: standing-equivalent physical height for an authored crouched attack.
const DATA:Dictionary={
	"hero_archer":[1024, 1536, 535.0, 27.0, 1479.0, 530.0, 11, 27, 978, 1484],
	"hero_archer_attack":[1024, 1536, 470.0, 297.0, 1467.0, 443.0, 11, 84, 1002, 1470, 1282.0],
	"hero_assassin":[690, 1023, 368.0, 55.0, 983.0, 390.0, 58, 51, 669, 988],
	"hero_assassin_mid":[581, 581, 310.0, 71.0, 561.0, 307.0, 104, 67, 478, 566],
	"hero_assassin_novice":[573, 597, 310.0, 20.0, 507.0, 310.0, 110, 16, 453, 511],
	"hero_assassin_prestige_1":[717, 1080, 361.046567, 14.709272, 1064.724987, 385.94633, 10, 10, 706, 1070],
	"hero_assassin_prestige_2":[751, 1080, 374.085154, 14.709272, 1064.724987, 398.986436, 12, 10, 740, 1070],
	"hero_assassin_prestige_3":[817, 1080, 403.954798, 12.498685, 1066.933193, 428.953408, 8, 8, 809, 1072],
	"hero_assassin_prestige_4":[930, 1080, 459.343066, 17.528796, 1066.994764, 484.233577, 8, 8, 922, 1072],
	"hero_berserker":[1024, 1536, 573.0, 95.0, 1518.0, 580.0, 12, 9, 1006, 1521],
	"hero_berserker_attack":[1752, 897, 580.0, 6.0, 893.0, 785.0, 1, 5, 1750, 894, 1468.0],
	"hero_mage":[645, 1058, 381.0, 65.0, 1011.0, 400.0, 105, 22, 622, 1016],
	"hero_mage_mid":[555, 587, 326.0, 66.0, 567.0, 300.0, 122, 63, 460, 572],
	"hero_mage_novice":[583, 611, 335.0, 24.0, 520.0, 326.0, 150, 20, 484, 525],
	"hero_mage_prestige_1":[674, 1080, 396.535744, 17.169231, 1065.046154, 417.580937, 11, 10, 664, 1070],
	"hero_mage_prestige_2":[696, 1080, 417.933014, 14.437018, 1065.007712, 439.023923, 10, 10, 686, 1070],
	"hero_mage_prestige_3":[892, 1080, 514.889846, 29.085366, 1067.378049, 535.748923, 8, 8, 884, 1072],
	"hero_mage_prestige_4":[978, 1080, 552.424481, 28.016277, 1067.365209, 573.291409, 8, 8, 970, 1072],
	"hero_warrior":[572, 1049, 275.0, 31.0, 988.0, 292.0, 22, 27, 503, 992],
	"hero_warrior_mid":[544, 581, 284.0, 59.0, 561.0, 279.0, 133, 54, 425, 566],
	"hero_warrior_novice":[556, 608, 278.0, 24.0, 520.0, 285.0, 135, 19, 425, 525],
	"hero_warrior_prestige_1":[609, 1080, 315.757439, 13.733469, 1065.167854, 334.428314, 10, 10, 599, 1070],
	"hero_warrior_prestige_2":[687, 1080, 384.72, 13.733469, 1065.167854, 403.4064, 10, 10, 677, 1070],
	"hero_warrior_prestige_3":[969, 1080, 517.609339, 11.583248, 1067.313585, 536.371298, 8, 8, 961, 1072],
	"hero_warrior_prestige_4":[1026, 1080, 524.84058, 12.66055, 1066.238532, 543.565217, 9, 9, 1017, 1071],
}
