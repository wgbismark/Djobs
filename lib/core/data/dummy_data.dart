import 'package:djobs/artisan/models/registration_options.dart' show tradeName, tradeIcon;
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:djobs/core/data/models.dart';

/// Dummy data mirroring the prototype (proto/shared.jsx, proto/skills.jsx).
/// Replace with API calls once the backend is live.

const categories = [
  ServiceCategory('plumbing', 'Plumbing', Symbols.plumbing_rounded, 'Fix leaks, pipes, taps and water issues'),
  ServiceCategory('electrical', 'Electrical', Symbols.electrical_services_rounded, 'Repairs, fittings, sockets and wiring support'),
  ServiceCategory('cleaning', 'Cleaning', Symbols.cleaning_services_rounded, 'Home, office and deep cleaning services'),
  ServiceCategory('handyman', 'Handyman', Symbols.handyman_rounded, 'Small repairs, fittings and general fixes'),
  ServiceCategory('tiling', 'Masonry & tiling', Symbols.grid_view_rounded, 'Floor and wall tiling, blockwork, plastering'),
];

/// A service by code. A code the phone doesn't know (any of the 23 trades) keeps its own name.
ServiceCategory categoryById(String id) =>
    categories.where((c) => c.id == id).firstOrNull ??
    (id.isEmpty ? categories.first : ServiceCategory(id, tradeName(id), tradeIcon(id), ''));

const artisans = [
  Artisan(
    id: 'kwame',
    name: 'Kwame Mensah',
    first: 'Kwame',
    trade: 'Plumber',
    rating: 4.9,
    jobs: 212,
    years: 9,
    area: 'East Legon',
    avail: 'today, 2–4 pm',
    price: 280,
    regId: 'DJ-ACC-04127',
    tone: Color(0xFF1C6E74),
    nvti: 'NVTI Grade I',
    bidNote: 'From your video it looks like a loose trap joint. If the pipe is cracked I may need to replace a section.',
    eta: 'can come today, 2–4 pm',
    bio: 'Licensed plumber with 9 years in residential and estate work. Specialist in leak tracing, kitchen and bathroom fittings, and polytank connections.',
    skills: ['leak', 'tank', 'heater', 'toilet', 'drain'],
  ),
  Artisan(
    id: 'abena',
    name: 'Abena Owusu',
    first: 'Abena',
    trade: 'Plumber',
    rating: 4.8,
    jobs: 148,
    years: 6,
    area: 'Madina',
    avail: 'in about 1 hour',
    price: 320,
    regId: 'DJ-ACC-03380',
    tone: Color(0xFF8A5A1F),
    nvti: 'CBT NC II',
    bidNote: 'Includes checking the tap connectors too. I can be there within the hour.',
    eta: 'can come in ~1 hour',
    bio: 'Fast-response plumbing for homes and small offices. Clean, careful work and clear quotes before I start.',
    skills: ['leak', 'toilet', 'drain', 'heater'],
  ),
  Artisan(
    id: 'yaw',
    name: 'Yaw Boateng',
    first: 'Yaw',
    trade: 'Plumber',
    rating: 4.7,
    jobs: 96,
    years: 4,
    area: 'Adenta',
    avail: 'tomorrow morning',
    price: 240,
    regId: 'DJ-ACC-05912',
    tone: Color(0xFF4B4F8C),
    eta: 'can come tomorrow morning',
    bio: 'NVTI-certified plumber. Pipe replacement, water heaters and general maintenance across Adenta and East Legon.',
    skills: ['leak', 'tank', 'paint'],
  ),
  Artisan(
    id: 'selorm',
    name: 'Selorm Kpodo',
    first: 'Selorm',
    trade: 'Electrician',
    rating: 4.8,
    jobs: 131,
    years: 7,
    area: 'Labone',
    avail: 'today, after 3 pm',
    price: 220,
    regId: 'DJ-ACC-02291',
    tone: Color(0xFF6B3A4A),
    nvti: 'NVTI Grade I',
    eta: 'can come today after 3 pm',
    bidNote: 'Sounds like a tripping breaker. I will test each circuit and replace the faulty socket if needed.',
    bio: 'Domestic electrician. Fault finding, sockets, lighting, DStv and CCTV installs.',
    skills: ['socket', 'wiring', 'fan', 'p-tv', 'p-cctv'],
  ),
  Artisan(
    id: 'rita',
    name: 'Rita Boakye',
    first: 'Rita',
    trade: 'Electrician',
    rating: 4.8,
    jobs: 175,
    years: 8,
    area: 'Airport',
    avail: 'in about 2 hours',
    price: 260,
    regId: 'DJ-ACC-01874',
    tone: Color(0xFF2F5D3A),
    nvti: 'CBT NC II',
    eta: 'can come in ~2 hours',
    bidNote: 'I carry spare breakers and sockets, so most fixes are done in one visit.',
    bio: 'Electrician focused on solar, inverters and safe house wiring.',
    skills: ['wiring', 'solar', 'ac', 'p-cctv'],
  ),
  Artisan(
    id: 'mavis',
    name: 'Mavis Tetteh',
    first: 'Mavis',
    trade: 'Cleaner',
    rating: 4.6,
    jobs: 120,
    years: 5,
    area: 'Osu',
    avail: 'tomorrow, 8 am',
    price: 180,
    regId: 'DJ-ACC-06630',
    tone: Color(0xFF7A4E2D),
    eta: 'can come tomorrow, 8 am',
    bidNote: 'I bring my own supplies. Deep clean of a 3-bedroom takes about 5 hours.',
    bio: 'Deep cleaning, post-construction cleaning and fumigation for homes and offices.',
    skills: ['deep', 'post', 'laundry', 'p-pest'],
  ),
  Artisan(
    id: 'ibrahim',
    name: 'Ibrahim Sulemana',
    first: 'Ibrahim',
    trade: 'Mason & tiler',
    rating: 4.5,
    jobs: 88,
    years: 11,
    area: 'Spintex',
    avail: 'this week',
    price: 450,
    regId: 'DJ-ACC-03127',
    tone: Color(0xFF4B4F8C),
    nvti: 'NVTI Grade II',
    eta: 'can start this week',
    bidNote: 'Price is labour only. I will confirm tile quantity after measuring.',
    bio: 'Floor and wall tiling, blockwork and plastering. Neat finishing guaranteed.',
    skills: ['tile', 'block', 'paint'],
  ),
  Artisan(
    id: 'efo',
    name: 'Efo Agbeko',
    first: 'Efo',
    trade: 'Handyman',
    rating: 4.7,
    jobs: 64,
    years: 4,
    area: 'East Legon',
    avail: 'today, 5 pm',
    price: 150,
    regId: 'DJ-ACC-07745',
    tone: Color(0xFF8A5A1F),
    eta: 'can come today, 5 pm',
    bidNote: 'Happy to help. I have all the tools for doors, shelves and furniture.',
    bio: 'Furniture assembly, door locks, curtains, shelves and small home repairs.',
    skills: ['furniture', 'door', 'curtain', 'paint'],
  ),
];

/// Real artisans met through the server (their estimates), looked up like the demo ones.
final liveArtisans = <String, Artisan>{};

/// Photo links for live artisans, once the API sends them (photo_url).
final livePhotos = <String, String>{};

/// Live artisans holding Artisan Pro (EstimateOffer.pro): shown with a Pro badge.
final livePro = <String>{};

/// How far each live artisan is from the job, in metres (EstimateOffer.distance_m).
final liveDistance = <String, int>{};

/// Live estimates the artisan changed after sending (changed_at).
final liveChanged = <String>{};

Artisan artisanById(String id) => liveArtisans[id] ?? artisans.firstWhere((a) => a.id == id);

/// Which artisans answer a job in each category (simulated bids).
const biddersByCategory = {
  'plumbing': ['kwame', 'abena', 'yaw'],
  'electrical': ['selorm', 'rita', 'efo'],
  'cleaning': ['mavis', 'efo'],
  'handyman': ['efo', 'yaw', 'ibrahim'],
  'tiling': ['ibrahim', 'efo'],
};

const skillDb = [
  Skill('leak', 'Leak repair', 'plumbing', ['leak', 'leaking', 'drip', 'dripping', 'water on the floor', 'sink', 'pipe', 'trap', 'cabinet']),
  Skill('tank', 'Polytank & pump install', 'plumbing', ['polytank', 'tank', 'pump', 'no water', 'pressure', 'borehole']),
  Skill('heater', 'Water heater repair', 'plumbing', ['heater', 'hot water', 'geyser', 'shower cold']),
  Skill('toilet', 'Toilet & cistern repair', 'plumbing', ['toilet', 'wc', 'cistern', 'flush', 'blocked toilet']),
  Skill('drain', 'Drain unblocking', 'plumbing', ['blocked', 'clog', 'drain', 'smell', 'gutter', 'sewage', 'soak']),
  Skill('socket', 'Sockets & switches', 'electrical', ['socket', 'switch', 'plug', 'sparks', 'spark', 'burning smell', 'outlet']),
  Skill('wiring', 'House wiring & fault finding', 'electrical', ['wiring', 'trip', 'tripping', 'breaker', 'fuse', 'no light', 'power', 'dumsor', 'meter']),
  Skill('fan', 'Ceiling fan & light fitting', 'electrical', ['fan', 'ceiling fan', 'bulb', 'light', 'chandelier', 'fitting']),
  Skill('ac', 'AC servicing & gas refill', 'electrical', ['ac', 'air condition', 'aircon', 'cooling', 'gas refill', 'not cooling', 'split unit']),
  Skill('solar', 'Solar & inverter install', 'electrical', ['solar', 'inverter', 'battery', 'panel', 'backup']),
  Skill('deep', 'Deep cleaning', 'cleaning', ['deep clean', 'cleaning', 'clean', 'dust', 'move-in', 'move out', 'after party', 'mop']),
  Skill('post', 'Post-construction cleaning', 'cleaning', ['after building', 'construction', 'paint stains', 'cement', 'renovation']),
  Skill('laundry', 'Laundry & ironing', 'cleaning', ['laundry', 'washing', 'iron', 'ironing', 'clothes']),
  Skill('furniture', 'Furniture assembly & repair', 'handyman', ['furniture', 'wardrobe', 'bed', 'assemble', 'cabinet door', 'hinge', 'drawer', 'table']),
  Skill('door', 'Doors, locks & burglar-proof', 'handyman', ['door', 'lock', 'key', 'burglar', 'handle', 'gate']),
  Skill('curtain', 'Curtains, shelves & mounting', 'handyman', ['curtain', 'shelf', 'mount', 'tv', 'mirror', 'hang', 'picture']),
  Skill('paint', 'Painting & wall repair', 'handyman', ['paint', 'painting', 'crack', 'wall', 'peeling', 'damp']),
  Skill('tile', 'Floor & wall tiling', 'tiling', ['tile', 'tiles', 'tiling', 'floor', 'bathroom floor', 'broken tile', 'grout']),
  Skill('block', 'Blockwork & plastering', 'tiling', ['block', 'blocks', 'plaster', 'fence wall', 'concrete', 'screed']),
  Skill('nanny', 'Nanny & childcare', 'cleaning', ['nanny', 'babysit', 'child', 'kids', 'baby']),
  Skill('cook', 'Home cook & catering', 'cleaning', ['cook', 'cooking', 'chef', 'catering', 'party food', 'meal']),
  // Artisan-suggested skills, pending review in the back office (NEW tag)
  Skill('p-tv', 'Satellite & DStv installation', 'electrical', ['dstv', 'satellite', 'dish', 'decoder', 'tv signal', 'gotv'], pending: true),
  Skill('p-pest', 'Fumigation & pest control', 'cleaning', [
    'pest',
    'cockroach',
    'cockroaches',
    'termite',
    'rats',
    'fumigate',
    'mosquito',
    'bed bugs',
  ], pending: true),
  Skill('p-cctv', 'CCTV & alarm installation', 'electrical', ['cctv', 'camera', 'alarm', 'security'], pending: true),
];

const shops = {
  'aop': Shop('aop', 'Abossey Okai Plumbing Supplies', 'Abossey Okai'),
  'mbm': Shop('mbm', 'Madina Building Mart', 'Madina'),
  'spe': Shop('spe', 'Spintex Electricals', 'Spintex'),
  'ocs': Shop('ocs', 'Osu Clean Supplies', 'Osu'),
};

const products = [
  Product('p2', 'Kitchen sink waste trap', 'aop', 45, 'Plumbing', Symbols.plumbing_rounded),
  Product('p4', 'Flexible tap connector · 40 cm', 'mbm', 35, 'Plumbing', Symbols.water_drop_rounded),
  Product('p1', 'PVC pipe ½" · 3 m', 'aop', 28, 'Plumbing', Symbols.straighten_rounded),
  Product('p3', 'Teflon tape · 3 pack', 'mbm', 12, 'Plumbing', Symbols.radio_button_checked_rounded),
  Product('p5', 'PVC solvent cement · 250 ml', 'aop', 30, 'Plumbing', Symbols.format_paint_rounded),
  Product('e1', '13A double socket', 'spe', 55, 'Electrical', Symbols.power_rounded),
  Product('e2', '2.5 mm cable · 10 m', 'spe', 120, 'Electrical', Symbols.cable_rounded),
  Product('t1', 'Tile adhesive · 20 kg', 'mbm', 95, 'Tiling', Symbols.grid_view_rounded),
  Product('c1', 'Multi-surface cleaner · 5 L', 'ocs', 80, 'Cleaning', Symbols.cleaning_services_rounded),
];

Product productById(String id) => products.firstWhere((p) => p.id == id);

const rides = [
  Ride('Bolt', 38, '4 min', Color(0xFF2F7D4F)),
  Ride('Yango', 35, '7 min', Color(0xFFB4472E)),
  Ride('Uber', 42, '6 min', Color(0xFF0A2430)),
  Ride('Partner okada', 22, '3 min', Color(0xFF8A5A1F)),
];

/// Sample past booking so Bookings is not empty for new accounts.
const sampleAddress = Address(label: 'Home', line: 'House 14, Lagos Avenue', area: 'East Legon, Accra', gps: 'GA-492-7731');
