import 'package:flutter/material.dart';

typedef Mood = ({String label, IconData icon});

/// By the name the server stores.
const moods = <String, Mood>{
  'happy': (label: 'Happy', icon: Icons.emoji_emotions_rounded),
  'calm': (label: 'Calm', icon: Icons.spa_rounded),
  'grateful': (label: 'Grateful', icon: Icons.favorite_rounded),
  'excited': (label: 'Excited', icon: Icons.celebration),
  'reflective': (label: 'Reflective', icon: Icons.psychology),
};
