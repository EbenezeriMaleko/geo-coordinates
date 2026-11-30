import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/land_map/models/location_media_models.dart';

void main() {
  test('resolved place_name is used by media items and location filters', () {
    final result = PaginatedLocationMedia.fromJson({
      'data': [
        {
          'id': 8,
          'location_id': 3,
          'file_name': 'boundary.jpg',
          'file_path': 'media/boundary.jpg',
          'type': 'image',
          'file_size': 1200,
          'location': {
            'id': 3,
            'name': 'Capture',
            'place_name': 'Mikocheni, Dar es Salaam',
            'latitude': '-6.77',
            'longitude': '39.24',
          },
        },
      ],
      'meta': {'total': 1},
      'filters': {
        'locations': [
          {
            'id': 3,
            'name': 'Capture',
            'place_name': 'Mikocheni, Dar es Salaam',
          },
        ],
      },
    });

    expect(result.items.single.location?.place, 'Mikocheni, Dar es Salaam');
    expect(result.locations.single.place, 'Mikocheni, Dar es Salaam');
  });
}
