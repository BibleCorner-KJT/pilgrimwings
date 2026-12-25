#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""Writes assets/pilgrim.json: holy places and journeys. The texts are our own.

kind | name | country | latitude | longitude | rank (1 = shown from far) | text | Scripture (KJV)
"""
import json, pathlib

PLACES = '''
bible|Bethlehem, Church of the Nativity|Holy Land|31.7043|35.2076|1|The birthplace of our Lord Jesus Christ. The church over the cave was built under Saint Constantine and Saint Helena and rebuilt in the sixth century.|Luke 2:1-20
bible|Jerusalem, Church of the Resurrection|Holy Land|31.7784|35.2297|1|Golgotha and the empty tomb of the Lord, under one roof. The first church here was consecrated in 335.|Matthew 28:1-10
bible|Nazareth|Holy Land|32.7046|35.3017|2|Here the Archangel Gabriel announced the birth of the Lord to the Virgin Mary, and here Jesus grew up.|Luke 1:26-38
bible|River Jordan, place of the Baptism|Jordan|31.8371|35.5503|2|The Lord was baptized by Saint John the Forerunner, and the Holy Trinity was revealed.|Matthew 3:13-17
bible|Sea of Galilee|Holy Land|32.8200|35.5900|2|Here the Lord called the fishermen, walked on the water and calmed the storm.|Mark 4:35-41
bible|Capernaum|Holy Land|32.8811|35.5751|3|The town where the Lord lived during much of His ministry, and where He healed many.|Matthew 4:13-16
bible|Mount Tabor|Holy Land|32.6869|35.3906|3|By tradition the mountain of the Transfiguration of the Lord.|Matthew 17:1-9
bible|Mount of Olives|Holy Land|31.7780|35.2450|4|The Lord prayed here before His Passion, and from here He ascended into heaven.|Acts 1:9-12
bible|Cana of Galilee|Holy Land|32.7469|35.3389|4|The first sign: water was made wine at a wedding, at the word of the Mother of the Lord.|John 2:1-11
bible|Jacob's Well, Nablus|Holy Land|32.2096|35.2853|4|The Lord spoke here with the Samaritan woman, whom the Church calls Saint Photini.|John 4:5-42
bible|Bethany, tomb of Lazarus|Holy Land|31.7714|35.2614|4|Lazarus was raised here after four days in the tomb.|John 11:1-44
bible|Joppa|Holy Land|32.0537|34.7505|4|Jonah took ship here, and here Saint Peter raised Tabitha and saw the vision of the sheet from heaven.|Acts 9:36-43
bible|Caesarea|Holy Land|32.5000|34.8917|4|Cornelius was baptized here by Saint Peter, and Saint Paul was held here for two years.|Acts 10:1-48
bible|Mount Carmel|Holy Land|32.7298|35.0497|4|The Prophet Elijah called down fire from heaven before the prophets of Baal.|1 Kings 18:17-40
bible|Mount Nebo|Jordan|31.7680|35.7256|3|Moses saw the promised land from here before he died.|Deuteronomy 34:1-5
bible|Mount Sinai|Egypt|28.5394|33.9750|2|By tradition the mountain where God gave the Law to Moses.|Exodus 19:16-20
bible|Tyre|Lebanon|33.2705|35.2038|3|The Lord came to the region of Tyre and Sidon and healed the daughter of a Canaanite woman. Saint Paul stayed here for seven days.|Matthew 15:21-28
bible|Sidon|Lebanon|33.5571|35.3715|4|A city of the Phoenicians. Saint Paul was allowed to visit his friends here on the way to Rome.|Acts 27:3
bible|Zarephath (Sarafand)|Lebanon|33.4580|35.2950|4|The Prophet Elijah stayed with a widow here in the famine; her oil and flour did not run out.|1 Kings 17:8-24
bible|The Cedars of God|Lebanon|34.2436|36.0486|3|Cedars from Lebanon were used in the Temple of Solomon, and are often named in the Psalms.|Psalm 92:12
bible|Damascus, house of Ananias|Syria|33.5113|36.3178|2|Saint Paul received his sight and was baptized in Damascus.|Acts 9:1-19
bible|Antioch|Turkey|36.2025|36.1606|1|The disciples were first called Christians here. The Church of Antioch was founded by Saints Peter and Paul.|Acts 11:19-26
bible|Tarsus|Turkey|36.9177|34.8950|3|The birthplace of Saint Paul.|Acts 21:39
bible|Ephesus|Turkey|37.9410|27.3420|1|Saint Paul taught here for more than two years, and Saint John the Theologian lived here. The Third Ecumenical Council met here in 431.|Acts 19:1-20
bible|Smyrna|Turkey|38.4186|27.1390|3|One of the seven churches of Revelation. Its bishop, Saint Polycarp, was a disciple of Saint John.|Revelation 2:8-11
bible|Pergamos|Turkey|39.1321|27.1840|3|One of the seven churches of Revelation.|Revelation 2:12-17
bible|Thyatira|Turkey|38.9200|27.8360|4|One of the seven churches of Revelation, and the home town of Saint Lydia.|Revelation 2:18-29
bible|Sardis|Turkey|38.4883|28.0403|4|One of the seven churches of Revelation. Saint Melito was bishop here.|Revelation 3:1-6
bible|Philadelphia|Turkey|38.3500|28.5170|4|One of the seven churches of Revelation, praised for its patience.|Revelation 3:7-13
bible|Laodicea|Turkey|37.8358|29.1075|4|One of the seven churches of Revelation, warned for being neither cold nor hot.|Revelation 3:14-22
bible|Patmos, Cave of the Apocalypse|Greece|37.3150|26.5450|1|Saint John the Theologian received the Revelation here, in exile. The monastery above the cave was founded in 1088.|Revelation 1:9-20
bible|Philippi, baptistery of Saint Lydia|Greece|41.0131|24.2864|2|Saint Lydia was baptized here with her household, the first Christians in Europe named in Acts.|Acts 16:11-15
bible|Thessalonica, Saint Demetrius|Greece|40.6389|22.9478|2|Saint Paul preached here and wrote two epistles to the church. The great church holds the relics of Saint Demetrius the Myrrh-streaming.|Acts 17:1-9
bible|Berea|Greece|40.5236|22.2030|3|Its people searched the Scriptures daily after Saint Paul had preached.|Acts 17:10-12
bible|Athens, the Areopagus|Greece|37.9722|23.7236|2|Saint Paul preached here about the unknown God, and Saint Dionysius the Areopagite believed.|Acts 17:16-34
bible|Corinth|Greece|37.9060|22.8790|2|Saint Paul worked here as a tentmaker for a year and a half, and wrote two epistles to its church.|Acts 18:1-18
bible|Crete, Fair Havens|Greece|34.9310|24.8010|3|Saint Paul's ship waited here before the great storm. Saint Titus became the first bishop of Crete.|Acts 27:7-13
bible|Malta, Saint Paul's Bay|Malta|35.9560|14.4010|2|Saint Paul was shipwrecked here and all on board were saved. He healed many on the island.|Acts 27:39-28:10
bible|Paphos|Cyprus|34.7580|32.4140|2|Saint Paul and Saint Barnabas preached before the governor Sergius Paulus, who believed.|Acts 13:6-12
bible|Mount Ararat|Turkey|39.7020|44.2980|2|The ark of Noah rested on the mountains of Ararat.|Genesis 8:1-4
bible|Ur of the Chaldees|Iraq|30.9626|46.1031|3|The city from which Abraham's family set out.|Genesis 11:31
bible|Babylon|Iraq|32.5421|44.4210|3|The place of exile, where the Prophet Daniel and the Three Holy Children stayed faithful.|Daniel 3:1-30
bible|Nineveh (Mosul)|Iraq|36.3594|43.1528|3|The city that repented at the preaching of the Prophet Jonah.|Jonah 3:1-10
bible|Old Cairo, Abu Serga|Egypt|30.0059|31.2301|3|By tradition the Holy Family rested here during the flight into Egypt.|Matthew 2:13-15
council|Nicaea (Iznik)|Turkey|40.4290|29.7210|1|The First Ecumenical Council in 325 confessed the Son as of one essence with the Father. The Seventh, in 787, restored the holy icons.|John 1:1-14
council|Constantinople, Hagia Sophia|Turkey|41.0086|28.9802|1|The great church of the Christian empire, finished in 537 under Saint Justinian. The Second, Fifth and Sixth Ecumenical Councils met in this city.|Ephesians 4:4-6
council|Chalcedon (Kadikoy)|Turkey|40.9900|29.0290|3|The Fourth Ecumenical Council, in 451, confessed the Lord as one Person in two natures.|Colossians 2:9
church|Phanar, Church of Saint George|Turkey|41.0292|28.9517|2|The church of the Ecumenical Patriarchate of Constantinople, with the relics of Saint John Chrysostom and Saint Gregory the Theologian.|
church|Alexandria, Patriarchate|Egypt|31.1985|29.8990|2|The Church of Alexandria was founded by Saint Mark the Evangelist. Saint Athanasius the Great was its bishop.|1 Peter 5:13
church|Damascus, Mariamite Cathedral|Syria|33.5099|36.3135|2|The cathedral of the Greek Orthodox Patriarchate of Antioch.|Acts 11:26
church|Mtskheta, Svetitskhoveli|Georgia|41.8421|44.7208|2|The mother cathedral of Georgia, which received the faith through Saint Nino, equal to the Apostles.|
church|Etchmiadzin|Armenia|40.1619|44.2911|3|The mother church of Armenia, founded in the time of Saint Gregory the Illuminator.|
church|Belgrade, Church of Saint Sava|Serbia|44.7981|20.4689|2|One of the largest Orthodox churches in the world, dedicated to the first Archbishop of Serbia.|
church|Sofia, Alexander Nevsky Cathedral|Bulgaria|42.6958|23.3329|2|The cathedral of the Bulgarian Patriarch.|
church|Bucharest, Patriarchal Cathedral|Romania|44.4247|26.0960|3|Dedicated to Saints Constantine and Helena, it holds the relics of Saint Demetrius of Basarabov.|
church|Moscow, Christ the Saviour|Russia|55.7446|37.6054|2|Destroyed in 1931 and rebuilt in the 1990s.|
church|Saint Petersburg, Kazan Cathedral|Russia|59.9343|30.3246|3|It keeps an icon of the Mother of God of Kazan, loved all over Russia.|
church|Kyiv, Saint Sophia|Ukraine|50.4529|30.5143|2|An eleventh-century church with the great mosaic of the praying Mother of God.|
church|Ohrid, Saint Clement|North Macedonia|41.1131|20.7945|3|Saint Clement and Saint Naum taught the Slavs here in their own language.|
church|Tirana, Resurrection Cathedral|Albania|41.3270|19.8170|4|Consecrated in 2014, a sign of the Church rising again after years of persecution.|
church|Nicosia, Saint John's Cathedral|Cyprus|35.1746|33.3683|4|The Church of Cyprus was founded by the Apostles Paul, Barnabas and Mark.|Acts 13:4-5
church|Larnaca, Church of Saint Lazarus|Cyprus|34.9115|33.6350|2|By tradition Saint Lazarus was the first bishop of Kition and was buried here.|John 11:43-44
church|Rome, Saint Paul Outside the Walls|Italy|41.8587|12.4769|2|Built over the tomb of the Apostle Paul.|2 Timothy 4:6-8
church|Rome, Saint Peter's|Italy|41.9022|12.4539|2|Built over the tomb of the Apostle Peter.|John 21:15-19
church|Rome, the Catacombs of Callixtus|Italy|41.8590|12.5100|4|Early Christians and many martyrs were buried here.|Revelation 7:13-17
church|Lalibela|Ethiopia|12.0319|39.0411|2|Eleven churches cut out of the rock, still in use by pilgrims.|
church|Aksum, Saint Mary of Zion|Ethiopia|14.1306|38.7200|3|The faith came to Ethiopia in the fourth century through Saint Frumentius.|Acts 8:26-39
church|Harissa, Basilica of Saint Paul|Lebanon|33.9836|35.6500|4|A church above the bay of Jounieh, near the shrine of Our Lady of Lebanon.|
church|Beirut, Saint George Cathedral|Lebanon|33.8963|35.5057|2|The Greek Orthodox cathedral of Beirut. Saint George is by tradition linked with this coast.|
church|Montreal, Saint George Cathedral|Canada|45.4980|-73.5975|4|The Antiochian Orthodox cathedral of Saint George, built for Christians from Syria and Lebanon.|
church|Sitka, Saint Michael's Cathedral|United States|57.0502|-135.3350|2|Saint Innocent of Alaska served here among the peoples of Alaska.|
church|San Francisco, Joy of All Who Sorrow|United States|37.7802|-122.4862|3|The cathedral where the relics of Saint John of Shanghai and San Francisco rest.|
church|Tokyo, Holy Resurrection Cathedral|Japan|35.6981|139.7658|2|Built by Saint Nicholas of Japan, equal to the Apostles.|
church|Lod, Church of Saint George|Holy Land|31.9530|34.8990|3|The tomb of the Great Martyr George.|
church|Bari, Basilica of Saint Nicholas|Italy|41.1303|16.8703|2|The relics of Saint Nicholas have rested here since 1087.|
church|Myra, Church of Saint Nicholas|Turkey|36.2449|29.9853|2|Saint Nicholas the Wonderworker was bishop of Myra in the fourth century.|Acts 27:5
church|Corfu, Church of Saint Spyridon|Greece|39.6257|19.9217|2|The incorrupt relics of Saint Spyridon, bishop and wonderworker, rest here.|
church|Tinos, Panagia Evangelistria|Greece|37.5420|25.1630|2|Pilgrims come to the wonderworking icon of the Annunciation, found in 1823.|
church|Patras, Church of Saint Andrew|Greece|38.2427|21.7280|2|The place of the martyrdom of the Apostle Andrew, the first-called.|John 1:40-42
monastery|Mount Athos|Greece|40.2560|24.2440|1|The Holy Mountain: twenty monasteries and more than a thousand years of prayer, under the protection of the Mother of God. By old rule only men may enter.|
monastery|Meteora|Greece|39.7217|21.6306|1|Monasteries built on pillars of rock from the fourteenth century on.|
monastery|Hosios Loukas|Greece|38.3953|22.7467|3|An eleventh-century monastery with famous mosaics.|
monastery|Souroti, Saint John the Theologian|Greece|40.4760|23.0880|3|The convent where Saint Paisios the Athonite is buried.|
monastery|Aegina, Saint Nectarios|Greece|37.7450|23.4830|2|Saint Nectarios lived his last years here and founded this convent.|
monastery|Saint Catherine's, Sinai|Egypt|28.5559|33.9760|1|One of the oldest monasteries still in use, built around the Burning Bush in the sixth century. It keeps very early icons and manuscripts.|Exodus 3:1-6
monastery|Saint Anthony's Monastery|Egypt|28.9246|32.3493|2|Near the cave of Saint Anthony the Great, father of monks.|Matthew 19:21
monastery|Wadi Natrun (Scetis)|Egypt|30.3190|30.3560|3|The desert of the Fathers, whose sayings are read to this day.|
monastery|Mar Saba|Holy Land|31.7049|35.3311|2|Founded by Saint Sabbas in 483. Saint John of Damascus lived and wrote here.|
monastery|Saint Gerasimos of the Jordan|Holy Land|31.8180|35.5000|4|Saint Gerasimos, who was served by a lion, lived in this desert.|
monastery|Mount of Temptation|Holy Land|31.8750|35.4310|3|A monastery on the cliff above Jericho, where by tradition the Lord fasted.|Matthew 4:1-11
monastery|Saydnaya|Syria|33.6990|36.3760|2|The convent of Our Lady of Saydnaya, founded by tradition under Saint Justinian.|
monastery|Maaloula, Saint Thecla|Syria|33.8440|36.5470|3|The convent of Saint Thecla, equal to the Apostles. In this village a form of Aramaic is still spoken.|
monastery|Balamand|Lebanon|34.3690|35.7790|2|A monastery of the Dormition, founded by Cistercians in 1157 and Orthodox since about 1600.|
monastery|Hamatoura|Lebanon|34.2790|35.9440|3|A monastery in the cliffs of the Kadisha valley, with old frescoes.|
monastery|Kadisha Valley|Lebanon|34.2430|35.9500|3|The holy valley, a refuge for monks and hermits since the first centuries.|Psalm 104:16
monastery|Kykkos|Cyprus|34.9839|32.7411|2|A monastery in the mountains with an icon of the Mother of God that tradition gives to Saint Luke.|
monastery|Soumela|Turkey|40.6901|39.6583|2|A monastery on a cliff above the forest, dedicated to the Mother of God.|
monastery|Cappadocia, Goreme|Turkey|38.6400|34.8450|1|Churches cut into the rock. Saint Basil the Great and Saint Gregory the Theologian came from this region.|1 Peter 1:1
monastery|Rila|Bulgaria|42.1333|23.3403|2|Founded by the disciples of Saint John of Rila in the tenth century.|
monastery|Studenica|Serbia|43.4867|20.5314|2|Founded by Saint Simeon, father of Saint Sava.|
monastery|Decani|Kosovo|42.5469|20.2660|3|A fourteenth-century monastery with one of the largest groups of medieval frescoes.|
monastery|Ostrog|Montenegro|42.6750|19.0292|2|A white monastery in a cliff, with the relics of Saint Basil of Ostrog.|
monastery|Voronet|Romania|47.5172|25.8642|3|Known for the painted Last Judgement on its outer wall, on a deep blue ground.|Matthew 25:31-46
monastery|Putna|Romania|47.8660|25.5980|4|Founded by Saint Stephen the Great, who is buried here.|
monastery|Kyiv Caves Lavra|Ukraine|50.4346|30.5572|1|Founded in 1051 by Saint Anthony. Saint Theodosius and many saints rest in its caves.|
monastery|Pochaiv Lavra|Ukraine|50.0040|25.5060|3|A large monastery with an icon and a footprint venerated as those of the Mother of God.|
monastery|Holy Trinity Lavra of Saint Sergius|Russia|56.3103|38.1303|1|Founded by Saint Sergius of Radonezh. Saint Andrei Rublev painted the icon of the Trinity for it.|Genesis 18:1-8
monastery|Valaam|Russia|61.3890|30.9450|2|A monastery on the islands of Lake Ladoga, known for its chant.|
monastery|Solovetsky|Russia|65.0244|35.7100|3|A monastery in the White Sea, and in the twentieth century a prison where many new martyrs suffered.|Hebrews 11:36-38
monastery|Diveyevo|Russia|55.0400|43.2450|2|The convent under the care of Saint Seraphim of Sarov, whose relics rest here.|
monastery|Optina|Russia|54.0530|35.8320|3|Home of the Optina elders, who gave counsel to all of Russia.|
monastery|David Gareja|Georgia|41.4470|45.3760|4|Cave monasteries founded by Saint David of Gareja in the sixth century.|
monastery|Holy Trinity, Jordanville|United States|42.9290|-74.9320|3|A monastery and seminary founded in 1930, known for its printing of prayer books.|
monastery|Saint Anthony's, Florence|United States|32.8780|-111.2760|3|A monastery in the Arizona desert, founded in 1995 by monks from Mount Athos.|
monastery|Spruce Island|United States|57.9090|-152.3500|3|Saint Herman of Alaska lived here as a hermit.|
monastery|Essex, Saint John the Baptist|United Kingdom|51.7890|0.8190|2|Founded in 1959 by Saint Sophrony, disciple of Saint Silouan the Athonite.|
monastery|Iona|United Kingdom|56.3350|-6.3915|2|Saint Columba came from Ireland in 563, and the faith spread from here.|
monastery|Lindisfarne|United Kingdom|55.6690|-1.8010|3|The Holy Island of Saint Aidan and Saint Cuthbert.|
monastery|Skellig Michael|Ireland|51.7707|-10.5386|3|Monks lived in stone huts on this rock in the ocean for centuries.|
monastery|Glendalough|Ireland|53.0105|-6.3275|4|Founded by Saint Kevin in the sixth century.|
church|Canterbury|United Kingdom|51.2798|1.0830|3|Saint Augustine of Canterbury began to preach here in 597.|
church|Lyon, Saint Irenaeus|France|45.7560|4.8150|3|Saint Irenaeus, who knew Saint Polycarp, was bishop here. Many were martyred in 177.|
church|Tours, Saint Martin|France|47.3930|0.6829|3|The tomb of Saint Martin, who shared his cloak with a beggar.|Matthew 25:40
church|Compostela|Spain|42.8806|-8.5446|2|By old tradition the resting place of the Apostle James, and the end of the great pilgrim way.|
church|Trier, Saint Helena|Germany|49.7562|6.6440|4|Saint Helena and Saint Constantine lived in this city, and by tradition she gave the first church here.|
church|Milan, Saint Ambrose|Italy|45.4625|9.1758|3|Saint Ambrose was bishop here and baptized Saint Augustine. The Edict of 313 gave Christians freedom.|
church|Ravenna, San Vitale|Italy|44.4205|12.1963|3|Mosaics of the sixth century, with Saint Justinian and Theodora.|
church|Hippo (Annaba)|Algeria|36.8820|7.7500|3|The city of Saint Augustine, who was bishop here until 430.|
church|Carthage|Tunisia|36.8528|10.3233|3|Saint Cyprian was bishop here, and Saints Perpetua and Felicity were martyred in 203.|
church|Edessa (Urfa)|Turkey|37.1500|38.7900|3|An early home of Syriac Christianity, where Saint Ephrem the Syrian taught.|
church|Chennai, Saint Thomas Mount|India|13.0067|80.1922|2|By tradition the place of the martyrdom of the Apostle Thomas.|John 20:24-29
'''
JOURNEYS = [
    ('Saint Paul: first journey', 'Acts 13-14', 'With Saint Barnabas, about the years 46 to 48.',
     [('Antioch', 36.2025, 36.1606), ('Seleucia', 36.1240, 35.9280), ('Salamis', 35.1850, 33.9000), ('Paphos', 34.7580, 32.4140), ('Perga', 36.9610, 30.8540), ('Antioch in Pisidia', 38.3060, 31.1890), ('Iconium', 37.8710, 32.4850), ('Lystra', 37.6000, 32.3400), ('Derbe', 37.3480, 33.3610), ('Attalia', 36.8850, 30.7040), ('Antioch', 36.2025, 36.1606)]),
    ('Saint Paul: second journey', 'Acts 15:36-18:22', 'With Saint Silas and Saint Timothy, about 49 to 52. The Gospel reaches Europe.',
     [('Antioch', 36.2025, 36.1606), ('Tarsus', 36.9177, 34.8950), ('Derbe', 37.3480, 33.3610), ('Lystra', 37.6000, 32.3400), ('Troas', 39.7520, 26.1590), ('Neapolis', 40.9370, 24.4120), ('Philippi', 41.0131, 24.2864), ('Thessalonica', 40.6389, 22.9478), ('Berea', 40.5236, 22.2030), ('Athens', 37.9722, 23.7236), ('Corinth', 37.9060, 22.8790), ('Ephesus', 37.9410, 27.3420), ('Caesarea', 32.5000, 34.8917), ('Jerusalem', 31.7784, 35.2297), ('Antioch', 36.2025, 36.1606)]),
    ('Saint Paul: third journey', 'Acts 18:23-21:17', 'About 53 to 57, with long years in Ephesus.',
     [('Antioch', 36.2025, 36.1606), ('Tarsus', 36.9177, 34.8950), ('Iconium', 37.8710, 32.4850), ('Ephesus', 37.9410, 27.3420), ('Troas', 39.7520, 26.1590), ('Philippi', 41.0131, 24.2864), ('Corinth', 37.9060, 22.8790), ('Philippi', 41.0131, 24.2864), ('Troas', 39.7520, 26.1590), ('Assos', 39.4900, 26.3370), ('Miletus', 37.5300, 27.2780), ('Rhodes', 36.4430, 28.2270), ('Patara', 36.2600, 29.3140), ('Tyre', 33.2705, 35.2038), ('Caesarea', 32.5000, 34.8917), ('Jerusalem', 31.7784, 35.2297)]),
    ('Saint Paul: the way to Rome', 'Acts 27-28', 'As a prisoner, about 59 to 61, through storm and shipwreck.',
     [('Caesarea', 32.5000, 34.8917), ('Sidon', 33.5571, 35.3715), ('Myra', 36.2449, 29.9853), ('Fair Havens', 34.9310, 24.8010), ('Malta', 35.9560, 14.4010), ('Syracuse', 37.0600, 15.2930), ('Rhegium', 38.1110, 15.6470), ('Puteoli', 40.8260, 14.1210), ('Rome', 41.8902, 12.4922)]),
    ('The seven churches of Revelation', 'Revelation 2-3', 'In the order in which the Lord speaks to them.',
     [('Patmos', 37.3150, 26.5450), ('Ephesus', 37.9410, 27.3420), ('Smyrna', 38.4186, 27.1390), ('Pergamos', 39.1321, 27.1840), ('Thyatira', 38.9200, 27.8360), ('Sardis', 38.4883, 28.0403), ('Philadelphia', 38.3500, 28.5170), ('Laodicea', 37.8358, 29.1075)]),
    ('The Exodus, traditional way', 'Exodus 12-19, Joshua 3-4', 'The exact way is not known. This is one traditional route.',
     [('Rameses', 30.7990, 31.8340), ('Succoth', 30.5500, 32.1000), ('Crossing of the sea', 29.9500, 32.5800), ('Marah', 29.3500, 32.9200), ('Elim', 29.1500, 33.0600), ('Rephidim', 28.7100, 33.6500), ('Mount Sinai', 28.5394, 33.9750), ('Ezion-geber', 29.5470, 34.9800), ('Kadesh-barnea', 30.6870, 34.4950), ('Mount Nebo', 31.7680, 35.7256), ('Jericho', 31.8710, 35.4440)]),
    ('Abraham', 'Genesis 11:31-13:18', 'From Ur to the land that God showed him.',
     [('Ur', 30.9626, 46.1031), ('Babylon', 32.5421, 44.4210), ('Haran', 36.8640, 39.0320), ('Damascus', 33.5113, 36.3178), ('Shechem', 32.2137, 35.2819), ('Bethel', 31.9300, 35.2200), ('Hebron', 31.5247, 35.1107)]),
    ('The flight into Egypt', 'Matthew 2:13-23', 'The Holy Family, in the tradition of the Church in Egypt.',
     [('Bethlehem', 31.7043, 35.2076), ('Gaza', 31.5020, 34.4660), ('Pelusium', 31.0420, 32.5430), ('Bubastis', 30.5720, 31.5140), ('Wadi Natrun', 30.3190, 30.3560), ('Old Cairo', 30.0059, 31.2301), ('Assiut', 27.1800, 31.1700)]),
]
out = []
for line in PLACES.strip().splitlines():
    f = line.split('|')
    assert len(f) == 8, line
    k, n, c, la, lo, r, t, s = f
    assert k in ('bible', 'church', 'monastery', 'council') and abs(float(la)) < 80 and t.endswith('.'), line
    out.append([k, n, c, float(la), float(lo), int(r), t, s])
assert len({o[1] for o in out}) == len(out)
p = pathlib.Path(__file__).resolve().parent.parent / 'assets/pilgrim.json'
p.write_text(json.dumps({'places': out, 'journeys': [[n, s, t, [list(q) for q in w]] for n, s, t, w in JOURNEYS]}, ensure_ascii=False, separators=(',', ':')))
print(len(out), 'places', len(JOURNEYS), 'journeys', p.stat().st_size // 1024, 'KB')
