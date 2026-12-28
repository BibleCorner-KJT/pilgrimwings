// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;

/// The story of "The Missing Traveller": what is seen, asked and answered.
/// The people are invented; the places are real.
sealed class Riddle {
  final String task, done;
  const Riddle(this.task, this.done);
}

/// Things to find in a painted place. Each says something.
class Look extends Riddle {
  final String scene;
  final Map<String, String> things;
  const Look(this.scene, super.task, this.things, [super.done = '']);
}

/// Torn paper.
class Torn extends Riddle {
  final String picture;
  final int across, down;
  final double shape;
  const Torn(this.picture, this.across, this.down, this.shape, super.task, super.done);
}

/// Rings that turn, on a round picture.
class Rings extends Riddle {
  final int n;
  const Rings(this.n, super.task, super.done);
}

/// One answer out of four, as words or as pictures [picture]0 to 3.
class Pick extends Riddle {
  final List<String> answers;
  final String picture, hint;

  /// The number of the right one, and the order in which they are shown.
  final int right;
  final bool watch, compass;
  const Pick(super.task, this.answers, this.right, this.hint, super.done, {this.picture = '', this.watch = false, this.compass = false});
}

/// A place on a map.
class Place2 extends Riddle {
  final double lat, lon, near;
  final bool ecuador;
  final String hint;
  const Place2(super.task, this.lat, this.lon, this.near, this.hint, super.done, {this.ecuador = false});
}

/// Cards to be put in order; they are written here in the right one.
class Order extends Riddle {
  final List<String> cards;
  final String hint;
  const Order(super.task, this.cards, this.hint, super.done);
}

/// A talk: every question may be asked.
class Talk extends Riddle {
  final String scene, who;
  final List<(String, String)> says;
  const Talk(this.scene, this.who, super.task, this.says, super.done);
}

/// Three of six things that prove something: the first three.
class Proof extends Riddle {
  final List<(String, String)> things;
  final String hint;
  const Proof(super.task, this.things, this.hint, super.done);
}

class Chapter {
  final String title, place, scene, intro;
  final List<Riddle> riddles;
  const Chapter(this.title, this.place, this.scene, this.intro, this.riddles);
}

const story = [
  Chapter('The suitcase nobody claimed', 'Doha', 'suitcase',
      'Hamad International Airport, at night. A suitcase has gone round and round on the belt since yesterday. Nobody has come for it. Open it, and find out whose it is.', [
    Look('suitcase', 'Look closely and tap what you find. Eight things in the suitcase have something to say.', {
      'boarding': 'A boarding pass, torn to pieces. The name can still be read: Elias Mora.',
      'receipt': 'A receipt for a fine brush and glue for old paper, 18 euros. This man mends old books.',
      'photo': 'An old photograph of a great hanging bridge. On the back: "Here I begin."',
      'watch': 'A pocket watch. It runs, but it shows a quite different time.',
      'tag': 'A luggage tag. Of the letters of the airport only two are left: I S.',
      'key': 'A small key with the number 7. It fits no lock of this suitcase.',
      'rope': 'A prayer rope of black wool. Orthodox Christians hold it while they pray the Jesus Prayer, one knot for each prayer. This one has been used for many years.',
      'coins': 'Coins from four countries: Turkey, Greece, Switzerland and Ecuador.',
    }),
    Torn('pass', 4, 3, 1000 / 620, 'Put the boarding pass together. Drag a piece to its place. Tap it to turn it round.',
        'Elias Mora, from Doha to Istanbul, seat 14C. But at the counter they remember something else: in seat 14C sat a mother with a sick child. He gave her his place, and nobody wrote down where he went.'),
    Pick('The watch shows ten past three. The clock of the airport shows ten past eleven. Doha is 3 hours ahead of UTC. Which city keeps the time of the watch?',
        ['Quito, UTC −5', 'London, UTC +0', 'Athens, UTC +2', 'Tokyo, UTC +9'], 0, 'The watch is 8 hours behind Doha. Take 8 away from 3.',
        'Quito, in Ecuador. Whoever carries the time of his home in his pocket has not forgotten it.', watch: true),
    Pick('The photograph shows a hanging bridge between two green shores, with domes behind it. Which one is it?', [], 0, 'A hanging bridge is carried by ropes of steel, not by an arch and not by stone.',
        'A bridge over the Bosporus. One shore lies in Europe, the other in Asia.', picture: 'bridge'),
    Place2('The pass, the tag and the photograph lead to the same city. Tap it on the map. You can pull the map larger with two fingers.', 41.01, 28.98, 1.8,
        'It lies where the Black Sea and the Mediterranean almost touch.', 'Istanbul. We take the next flight.'),
  ]),
  Chapter('The forgotten letter', 'Istanbul', 'street',
      'An evening in the old streets by the water. The number on the key is the number of a house. A seller of lamps remembers a man with a white hat who carried an old box.', [
    Look('street', 'Look closely. Seven things in this street have something to say.', {
      'lamp': 'Lamps of coloured glass. The seller says: "The man with the hat? He went to the blue door."',
      'letter': 'A letter under the mat of the blue door. It is addressed to Mateo Mora, and it came back unopened.',
      'cat': 'The cat of the street. She has seen everything and says nothing.',
      'tea': 'A glass of tea, still warm. Somebody was here a moment ago.',
      'stamp': 'A stamp from Ecuador. It has come off an old letter.',
      'key': 'The second key of number 7. He must have lost it here.',
      'book': 'A leather box, made like a book. Its round lid has rings that turn.',
    }),
    Rings(4, 'The rings of the lid can be turned. Tap a ring until the picture is whole.', 'A ship under the sun and the moon. The box opens. Inside lies a bundle of letters.'),
    Order('Put the letters in the order in which they were posted, the oldest first.',
        ['Sígsig  03.05.1984', 'Quito  21.11.1984', 'Zürich  14.02.1985', 'Athens  30.08.1991', 'Istanbul  17.06.1998'], 'The last four figures are the year. For the same year, look at the month in the middle.',
        'All of them are from Elias to his brother Mateo, and all of them came back. The first one says: "I took our father\'s book with me and sold it. Forgive me."'),
    Pick('In one letter he calls Istanbul by the name of the emperor who made it his capital in the year 330. What was the name?',
        ['Constantinople', 'Alexandria', 'Antioch', 'Carthage'], 0, 'The emperor was Constantine the Great.', 'Constantinople, the city of Constantine. Before him it was a small Greek town, Byzantium.'),
    Place2('The last letter says: "I will ask the monks who live between heaven and earth, on the pillars of rock in the middle of Greece. Our father\'s book came from them." Show the place.',
        39.72, 21.63, 1.5, 'Look for the mainland of Greece, half way between Athens and the northern border.', 'Meteora. The name means: hanging in the air.'),
  ]),
  Chapter('The house on the rock', 'Meteora', 'library',
      'Meteora, in Greece. Stairs cut into the rock lead up to a monastery. In our story an old monk, Father Nektarios, opens the door and takes you to the library.', [
    Look('library', 'Look closely. Six things in the library have something to say.', {
      'candle': 'A candle of beeswax. Somebody has read here through the night.',
      'gospel': 'The Gospels, bound in red, with the cross on the cover. This is not the book of the two brothers.',
      'register': 'The book of the guests. The last name: Elias Mora. A monk has written beside it: "He wept. Then he worked until morning."',
      'lens': 'The magnifying glass of a man who mends old books.',
      'card': 'A postcard with a mountain like a horn. "I have what you are looking for. H. Keller."',
      'rope': 'Another prayer rope. Father Nektarios ties them himself, and says a prayer with every knot.',
    }),
    Talk('library', 'Father Nektarios', 'Ask Father Nektarios. Two answers are enough, but he will answer everything.', [
      ('Was Elias Mora here?', 'He was. He asked for nothing but a table and a light.'),
      ('What book is he looking for?', 'A Gospel, written by hand. A monk of this house gave it to a sailor who had saved his life. The sailor took it home over the ocean. He was the father of Elias.'),
      ('Why did he weep?', 'The father left the book to both his sons. Elias sold it in secret and went away. That was forty years ago, and his brother has not spoken to him since.'),
      ('Is he in danger?', 'No. He is going to ask for forgiveness. That is a hard road, but not a dangerous one.'),
    ], 'One page of the book had stayed in the monastery. Elias mended it in that night.'),
    Torn('page', 4, 4, 1, 'Put the page together, as Elias did.', 'The page is whole again. The rest of the book was sold in Switzerland.'),
    Pick('The mountain on the postcard looks like a horn. Which one is it?', [], 0, 'A horn is steep on both sides and ends in a point.',
        'The Matterhorn, 4,478 metres high, on the border of Switzerland and Italy.', picture: 'mountain'),
    Place2('Show on the map where this mountain stands.', 45.98, 7.66, 1.5, 'Look between France, Italy and Germany, in the south of the small country in the middle.',
        'At its foot lies Zermatt. One gets there by train.'),
  ]),
  Chapter('The mountain railway', 'Zermatt', 'swiss', 'Switzerland, in the last light. A red train climbs up the valley. Mrs Keller, who collects old books, lives where the rails end.', [
    Order('Four tickets have fallen on the floor. Put them in order: each train leaves after the one before has arrived.',
        ['Zürich 09:02 – Bern 09:58', 'Bern 10:07 – Visp 11:02', 'Visp 11:08 – Täsch 12:10', 'Täsch 12:15 – Zermatt 12:27'], 'Every train begins in the town where the one before it ended.',
        'Zürich, Bern, Visp, Täsch, Zermatt. You can travel this way yourself; only the times are made up.'),
    Talk('swiss', 'Mrs Keller', 'Ask Mrs Keller. Two answers are enough.', [
      ('Did you buy the book?', 'Yes, in 1985, from a young man with sad eyes. I did not know that it was not his alone.'),
      ('Is it still here?', 'No. I gave it back to him yesterday.'),
      ('What did he pay for it?', 'Nothing. I only asked for a promise: that he puts it into the hands of his brother himself.'),
      ('How did he come here?', 'By bus, by ship and by train. He said: I am in no hurry, I have to think of the right words.'),
    ], 'She shows you a photograph that he took from the window of the train when he left.'),
    Pick('He took it in the evening. He looked forward, and the sun was setting on his left. Which way did the train go?', ['North', 'East', 'South', 'West'], 0,
        'The sun sets in the west. Turn yourself so that the west is on your left.', 'North, down the valley and away from the mountain. He has the book, and he is on his way.', compass: true),
    Proof('Where is he going? Choose the three things that prove it.', [
      ('watch', 'The watch shows the time of Quito'),
      ('letter', 'His first letter was posted in Sígsig'),
      ('book', 'He has promised to give the book to his brother'),
      ('tea', 'The tea in Istanbul was still warm'),
      ('receipt', 'He bought glue and a brush'),
      ('cat', 'The cat said nothing'),
    ], 'Look for a time, a place and a promise.', 'To Ecuador, to the brother whom he has not seen for forty years.'),
    Place2('Show the capital of Ecuador on the map.', -.18, -78.47, 2.2, 'The red line is the equator. Follow it to the west coast of South America.', 'Quito. A long flight over the ocean.'),
  ]),
  Chapter('The middle of the world', 'Quito', 'quito',
      'Quito lies 2,850 metres above the sea, between volcanoes. The equator, the line around the middle of the earth, runs just north of the city.', [
    Look('quito', 'Look closely. Six things on this square have something to say.', {
      'rose': 'Roses. High up on the equator they have much light all the year, and their stems grow long and straight.',
      'cacao': 'A cacao pod. Chocolate is made from the beans inside it.',
      'hat': 'A hat woven from toquilla straw. The world calls it a Panama hat, but it comes from Ecuador. The seller knows a man called Mora who weaves them.',
      'card': 'A postcard to Mateo Mora without a stamp. Elias wanted to bring it himself. A photograph sticks to it.',
      'bird': 'A hummingbird. It can stand still in the air.',
      'coins': 'Dollars. Ecuador has used them since the year 2000.',
    }),
    Pick('You stand on the equator, at noon, on the day in March when day and night are equally long. What does the shadow of a stick look like?', [], 0, 'On this day the sun stands straight above the equator.',
        'There is none. That happens here twice a year, in March and in September.', picture: 'shadow'),
    Pick('The photograph on the postcard shows a church in the town of Cuenca, with three great domes. Which one is it?', [], 0, 'Count the domes.',
        'The new cathedral of Cuenca. Its domes are covered with blue and white tiles.', picture: 'church'),
    Place2('The seller says: "The hats of Mora are woven in Sígsig. Go to Cuenca, and from there a little to the south-east." The red dot is Cuenca. Tap Sígsig.', -3.05, -78.79, .17,
        'Pull the map larger. South-east is below the red dot and to the right, very near.', 'Sígsig, a small town in the mountains. Its women and men have woven hats for generations.', ecuador: true),
  ]),
  Chapter('The last journey', 'Sígsig', 'sigsig', 'Sígsig, in the evening. A white house, hats on a line, light in the window. You hear two voices.', [
    Torn('family', 4, 3, 1000 / 760, 'By the door hangs a photograph that was torn long ago. Put it together.',
        'Two boys, and between them their father with the book. Each brother had kept one half for forty years.'),
    Proof('Before you knock: why did Elias Mora disappear? Choose the three things that prove it.', [
      ('boarding', 'He gave his seat to a mother with a sick child'),
      ('ticket', 'He went on by bus, ship and train'),
      ('book', 'He had promised to carry the book home himself'),
      ('lamp', 'The seller of lamps saw a white hat'),
      ('bird', 'The hummingbird stood still in the air'),
      ('lens', 'He left his magnifying glass in the library'),
    ], 'Why was he not on the plane, how did he travel, and what for?',
        'Nobody had taken him away. He gave up his seat, travelled where nobody writes down names, and carried the book home with his own hands.'),
    Talk('sigsig', 'Mateo Mora', 'An old man opens the door. Speak with him.', [
      ('Is Elias Mora here?', 'My brother is here. For forty years I have not said these words: my brother.'),
      ('Have you forgiven him?', 'I was angry for so long that I had forgotten how to be glad. Then he stood at the door and had the eyes of our father.'),
      ('And the book?', 'It lies on the table, open. We have read from it together this evening.'),
      ('This suitcase belongs to him.', 'Then everything has come home.'),
    ], 'Elias opens the suitcase, takes out the watch and laughs. It is right again: he is at home.'),
  ]),
];

/// What the story takes from the world, and what it does not.
const truths = [
  ('True', 'The cities, the bridge over the Bosporus, the monasteries of Meteora, the railway to Zermatt, the Matterhorn, the equator near Quito, the cathedral of Cuenca and the hats of Sígsig.'),
  ('Told by the Church and by history', 'Hermits have lived on the rocks of Meteora for about a thousand years. The great monasteries were built from the 14th century on.'),
  ('Invented', 'Elias and Mateo Mora, Father Nektarios, Mrs Keller, the box, the book, the letters and the times of the trains.'),
];

/// Pieces on a table: which piece lies in each place, and whether it is
/// upside down.
class Pieces {
  final int n;
  final List<int> at;
  final List<bool> turned;
  Pieces._(this.n, this.at, this.turned);
  factory Pieces(int n, int seed) {
    final r = math.Random(seed), at = [for (var i = 0; i < n; i++) i];
    // Nobody lies in its own place at the beginning.
    do {
      at.shuffle(r);
    } while ([for (var i = 0; i < n; i++) if (at[i] == i) i].isNotEmpty);
    return Pieces._(n, at, [for (var i = 0; i < n; i++) r.nextBool()]);
  }
  void swap(int a, int b) {
    final x = at[a], t = turned[a];
    at[a] = at[b];
    turned[a] = turned[b];
    at[b] = x;
    turned[b] = t;
  }

  bool right(int place) => at[place] == place && !turned[place];
  bool get whole => [for (var i = 0; i < n; i++) if (!right(i)) i].isEmpty;

  /// Puts one more piece where it belongs.
  void help() {
    for (var i = 0; i < n; i++) {
      if (right(i)) continue;
      swap(i, at.indexOf(i));
      turned[i] = false;
      return;
    }
  }
}
