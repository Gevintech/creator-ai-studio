import 'package:flutter/material.dart';

import 'models.dart';

class Assets {
  static const fireFlower = 'assets/images/fire-flower.jpg';
  static const amberEclipse = 'assets/images/amber-eclipse.jpg';
  static const moltenRibbons = 'assets/images/molten-ribbons.jpg';
  static const silkFigure = 'assets/images/silk-figure.jpg';

  static const all = [silkFigure, fireFlower, amberEclipse, moltenRibbons];
}

const feedCategories = ['All', 'Cinematic', 'Animation', '3D Render', 'Portrait', 'Abstract'];

const feedItems = <FeedItem>[
  FeedItem(
    id: 'feed-deep-space',
    title: 'Deep Space. Eternal Craftsmanship. Limitless Vision.',
    category: 'Cinematic',
    asset: Assets.silkFigure,
    type: MediaType.video,
    author: 'Nova Studio',
    duration: '0:12',
    prompt: 'A faceless sculpture wrapped in ivory silk dissolving into golden sand, black void, slow orbit camera, cinematic rim light',
  ),
  FeedItem(
    id: 'feed-eclipse',
    title: 'Walking Into The Amber Eclipse',
    category: 'Cinematic',
    asset: Assets.amberEclipse,
    type: MediaType.video,
    author: 'Orbit Films',
    duration: '0:08',
    prompt: 'Astronaut in an obsidian suit facing a glowing amber eclipse, dust drifting, anamorphic lens, 35mm film grain',
  ),
  FeedItem(
    id: 'feed-bloom',
    title: 'Bloom Of Living Fire',
    category: 'Abstract',
    asset: Assets.fireFlower,
    type: MediaType.image,
    author: 'Lumen',
    prompt: 'A luminous orange flower with translucent silk petals made of fire, macro, pitch black background',
  ),
  FeedItem(
    id: 'feed-ribbons',
    title: 'Molten Glass Ribbons',
    category: '3D Render',
    asset: Assets.moltenRibbons,
    type: MediaType.image,
    author: 'Form Lab',
    prompt: 'Molten amber glass ribbons twisting with smoky ivory fabric, octane render, studio lighting',
  ),
  FeedItem(
    id: 'feed-sand-portrait',
    title: 'Portrait Made Of Golden Dust',
    category: 'Portrait',
    asset: Assets.silkFigure,
    type: MediaType.image,
    author: 'Atelier K',
    prompt: 'Editorial portrait silhouette dissolving into golden particles, warm rim light, luxury fashion mood',
  ),
  FeedItem(
    id: 'feed-petal-loop',
    title: 'Petals That Breathe - Seamless Loop',
    category: 'Animation',
    asset: Assets.fireFlower,
    type: MediaType.video,
    author: 'Loopworks',
    duration: '0:06',
    prompt: 'Seamless loop of a glowing fire flower opening and closing, soft particles, dark background',
  ),
  FeedItem(
    id: 'feed-liquid-orbit',
    title: 'Liquid Orbit',
    category: 'Animation',
    asset: Assets.moltenRibbons,
    type: MediaType.video,
    author: 'Motion Nine',
    duration: '0:10',
    prompt: 'Amber liquid ribbons orbiting in zero gravity, smooth slow motion, cinematic depth of field',
  ),
  FeedItem(
    id: 'feed-lone-voyager',
    title: 'The Lone Voyager',
    category: '3D Render',
    asset: Assets.amberEclipse,
    type: MediaType.image,
    author: 'Kepler Arts',
    prompt: 'Lone astronaut silhouette, giant amber sun, volumetric haze, hyper detailed 3D render',
  ),
];

const videoPresets = ['Cyberpunk City', 'Magical Portal', 'Ocean Wave', 'Golden Hour', 'Desert Storm'];
const imageStyles = ['Photoreal', 'Cinematic', 'Anime', '3D Render', 'Oil Paint', 'Neon'];

const presetPrompts = {
  'Cyberpunk City': 'A slow dolly shot through a rain-soaked cyberpunk city at night, neon reflections, volumetric fog',
  'Magical Portal': 'A glowing amber portal opening in an ancient forest, sparks swirling, camera pushes in',
  'Ocean Wave': 'A towering ocean wave frozen in golden sunset light, slow motion spray, aerial shot',
  'Golden Hour': 'Silk fabric drifting across sand dunes at golden hour, warm haze, cinematic',
  'Desert Storm': 'A massive sandstorm rolling over a desert city, dramatic lighting, wide angle',
};

const sampleNotifications = <AppNotification>[
  AppNotification(
    title: 'Your video is ready',
    body: '"Walking Into The Amber Eclipse" finished rendering in HD.',
    ago: '2m',
    icon: Icons.videocam_rounded,
  ),
  AppNotification(
    title: 'New style unlocked',
    body: 'Try the new Cinematic Film preset in the Image Studio.',
    ago: '1h',
    icon: Icons.auto_awesome_rounded,
  ),
  AppNotification(
    title: 'Weekly credits added',
    body: '+40 credits were added to your account.',
    ago: '1d',
    icon: Icons.bolt_rounded,
  ),
];

const keepFace = 'Keep the same person, face, identity and pose.';

/// One-tap photo effects shown on Home.
const aiEffects = <AiEffect>[
  AiEffect(
    name: 'Bring to life',
    icon: Icons.play_circle_fill_rounded,
    type: MediaType.video,
    colors: [Color(0xFFFF8A00), Color(0xFFE52E71)],
    prompt: 'The person in the photo comes to life: natural blink, gentle smile and subtle head movement, soft breeze in the hair, slow cinematic push-in.',
  ),
  AiEffect(
    name: 'Anime',
    icon: Icons.auto_awesome_rounded,
    type: MediaType.image,
    colors: [Color(0xFF7F5AF0), Color(0xFF2CB1FF)],
    prompt: 'Redraw this photo as a dreamy hand-painted anime film still, soft pastel sky, warm light. $keepFace',
  ),
  AiEffect(
    name: '3D cartoon',
    icon: Icons.emoji_emotions_rounded,
    type: MediaType.image,
    colors: [Color(0xFF00C9A7), Color(0xFF2E86DE)],
    prompt: 'Turn this photo into a cute 3D animated movie character render, big expressive eyes, soft studio lighting. $keepFace',
  ),
  AiEffect(
    name: 'Pro headshot',
    icon: Icons.badge_rounded,
    type: MediaType.image,
    colors: [Color(0xFF434343), Color(0xFF8E8E8E)],
    prompt: 'Make this a professional LinkedIn headshot: business attire, clean soft grey studio background, flattering soft light. $keepFace',
  ),
  AiEffect(
    name: 'Restore photo',
    icon: Icons.auto_fix_high_rounded,
    type: MediaType.image,
    colors: [Color(0xFFB07D48), Color(0xFF6B4423)],
    prompt: 'Restore this old photo: remove scratches, dust and blur, fix faded colors, colorize naturally, sharp detail. Keep everything else the same.',
  ),
  AiEffect(
    name: 'Dance',
    icon: Icons.music_note_rounded,
    type: MediaType.video,
    colors: [Color(0xFFFF4ECD), Color(0xFF7F00FF)],
    prompt: 'The person in the photo starts dancing happily to upbeat music, smooth natural moves, camera steady, same outfit and place.',
  ),
  AiEffect(
    name: 'Watercolor',
    icon: Icons.brush_rounded,
    type: MediaType.image,
    colors: [Color(0xFF56CCF2), Color(0xFF2F80ED)],
    prompt: 'Repaint this photo as a delicate watercolor painting on textured paper, soft bleeding colors. $keepFace',
  ),
  AiEffect(
    name: 'Cyberpunk',
    icon: Icons.bolt_rounded,
    type: MediaType.image,
    colors: [Color(0xFFFF00A8), Color(0xFF00F0FF)],
    prompt: 'Place the person in a rainy neon cyberpunk city at night, glowing pink and cyan lights, cinematic. $keepFace',
  ),
  AiEffect(
    name: 'Beach trip',
    icon: Icons.beach_access_rounded,
    type: MediaType.image,
    colors: [Color(0xFFF7B733), Color(0xFFFC4A1A)],
    prompt: 'Change the background to a sunny tropical beach at golden hour with turquoise water. $keepFace',
  ),
  AiEffect(
    name: 'Product shot',
    icon: Icons.shopping_bag_rounded,
    type: MediaType.image,
    colors: [Color(0xFF232526), Color(0xFF414345)],
    prompt: 'Turn this into a premium e-commerce product photo: clean studio backdrop, soft reflections, crisp lighting. Keep the product exactly the same.',
  ),
  AiEffect(
    name: 'Cinematic zoom',
    icon: Icons.movie_filter_rounded,
    type: MediaType.video,
    colors: [Color(0xFF0F2027), Color(0xFF2C5364)],
    prompt: 'Slow dramatic cinematic camera dolly-in on the scene, subtle parallax, light particles drifting, film look.',
  ),
];
