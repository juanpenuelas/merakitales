import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merakitales/admin/services/drafts_service.dart';

void main() {
  for (final premium in [true, false]) {
    test('poner premium a $premium conserva la categoria del borrador',
        () async {
      final db = FakeFirebaseFirestore();
      final ref = db.collection('tale_drafts').doc('d1');
      await ref.set({'is_premium_tale': !premium, 'category_id': 'aventuras'});

      await DraftsService(db: db)
          .updateDraftPremium(draftId: 'd1', isPremiumTale: premium);

      final data = (await ref.get()).data()!;
      expect(data['is_premium_tale'], premium);
      expect(data['category_id'], 'aventuras');
    });
  }
}
