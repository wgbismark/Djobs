import 'package:flutter_test/flutter_test.dart';

import 'package:djobs/artisan/screens/onboarding/kyc_screen.dart';
import 'package:djobs/artisan/screens/onboarding/profile_setup_screen.dart';

List<String> _missing({
  bool resubmission = false,
  bool fullNameValid = true,
  bool ghanaCardValid = true,
  bool hasLocation = true,
  bool hasMobileMoneyNetwork = true,
  bool validMobileMoneyNumber = true,
  bool hasRegionOrDistrict = true,
  bool hasTrade = true,
  bool acceptedTerms = true,
  bool hasSelfie = true,
  int workPhotoCount = 2,
  bool hasCertificate = false,
  int resubmittedDocumentCount = 0,
}) => artisanRegistrationMissingRequirements(
  resubmission: resubmission,
  fullNameValid: fullNameValid,
  ghanaCardValid: ghanaCardValid,
  hasLocation: hasLocation,
  hasMobileMoneyNetwork: hasMobileMoneyNetwork,
  validMobileMoneyNumber: validMobileMoneyNumber,
  hasRegionOrDistrict: hasRegionOrDistrict,
  hasTrade: hasTrade,
  acceptedTerms: acceptedTerms,
  hasSelfie: hasSelfie,
  workPhotoCount: workPhotoCount,
  hasCertificate: hasCertificate,
  resubmittedDocumentCount: resubmittedDocumentCount,
);

void main() {
  test('profile step lists missing requirements', () {
    expect(
      artisanProfileMissingRequirements(
        fullNameValid: true,
        tradeSelected: true,
        requiredLocationSelected: false,
        skillCount: 0,
        experienceValid: true,
      ),
      ['Choose your region and district', 'Choose at least one skill'],
    );
    expect(
      artisanProfileMissingRequirements(
        fullNameValid: true,
        tradeSelected: true,
        requiredLocationSelected: true,
        skillCount: 1,
        experienceValid: true,
      ),
      isEmpty,
    );
  });

  test(
    'profile requires a manually entered experience value, including zero',
    () {
      expect(
        artisanProfileMissingRequirements(
          fullNameValid: true,
          tradeSelected: true,
          requiredLocationSelected: true,
          skillCount: 1,
          experienceValid: false,
        ),
        ['Enter your years of experience (0 if you’re new)'],
      );
      expect(
        artisanProfileMissingRequirements(
          fullNameValid: true,
          tradeSelected: true,
          requiredLocationSelected: true,
          skillCount: 1,
          experienceValid: true,
        ),
        isEmpty,
      );
    },
  );

  test('explains the missing MoMo network and work evidence', () {
    expect(_missing(hasMobileMoneyNetwork: false, workPhotoCount: 0), [
      'Choose your MoMo network',
      'Upload 2 work photos or a certificate',
    ]);
  });

  test('two work photos or a certificate satisfy the evidence requirement', () {
    expect(_missing(workPhotoCount: 1), [
      'Upload 2 work photos or a certificate',
    ]);
    expect(_missing(workPhotoCount: 0, hasCertificate: true), isEmpty);
    expect(_missing(), isEmpty);
  });

  test('resubmission only requires at least one requested document', () {
    expect(_missing(resubmission: true), [
      'Upload at least one requested document',
    ]);
    expect(_missing(resubmission: true, resubmittedDocumentCount: 1), isEmpty);
  });
}
