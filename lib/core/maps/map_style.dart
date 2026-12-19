/// D-JOBS map look: quiet greys so our pins and routes carry the colour,
/// emerald parks to match the brand, business clutter hidden.
const mapStyleLight = '''
[
  {"elementType":"geometry","stylers":[{"color":"#eef0f2"}]},
  {"elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#6b7280"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#f6f7f8"}]},
  {"featureType":"administrative.land_parcel","stylers":[{"visibility":"off"}]},
  {"featureType":"administrative.neighborhood","elementType":"labels.text.fill","stylers":[{"color":"#4b5563"}]},
  {"featureType":"poi","stylers":[{"visibility":"off"}]},
  {"featureType":"poi.park","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#d5eedf"}]},
  {"featureType":"poi.park","elementType":"labels","stylers":[{"visibility":"off"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#ffffff"}]},
  {"featureType":"road","elementType":"labels.text.fill","stylers":[{"color":"#8a9099"}]},
  {"featureType":"road.arterial","elementType":"geometry","stylers":[{"color":"#ffffff"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#e2e5e9"}]},
  {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#d3d7dc"}]},
  {"featureType":"road.local","elementType":"labels","stylers":[{"visibility":"simplified"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#c7e3ea"}]},
  {"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#7aa5b0"}]}
]
''';

const mapStyleDark = '''
[
  {"elementType":"geometry","stylers":[{"color":"#141518"}]},
  {"elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#7c828c"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#0a0a0b"}]},
  {"featureType":"administrative.land_parcel","stylers":[{"visibility":"off"}]},
  {"featureType":"poi","stylers":[{"visibility":"off"}]},
  {"featureType":"poi.park","stylers":[{"visibility":"on"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#10261c"}]},
  {"featureType":"poi.park","elementType":"labels","stylers":[{"visibility":"off"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#24262b"}]},
  {"featureType":"road","elementType":"labels.text.fill","stylers":[{"color":"#6b7079"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#30333a"}]},
  {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#1b1d21"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#0c1a20"}]},
  {"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#3d5a63"}]}
]
''';
