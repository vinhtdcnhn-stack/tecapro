import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/features/approvals/ap_builder.dart';
import 'package:qlda_mobile/features/approvals/ap_builder_fields.dart';
import 'package:qlda_mobile/features/approvals/ap_data.dart';

void main() {
  final req = {
    'id': 5,
    'requester_id': 10,
    'status': 'pending',
    'current_step': 2,
    'steps': [
      {
        'step_order': 1,
        'status': 'approved',
        'approvers': [
          {'approver_id': 20, 'decision': 'approved'},
        ],
      },
      {
        'step_order': 2,
        'status': 'pending',
        'approvers': [
          {'approver_id': '21', 'decision': 'pending'},
          {'approver_id': 22, 'decision': 'approved'},
        ],
      },
    ],
  };

  test('apCanDecide: chỉ người duyệt đang chờ ở bước hiện tại (id chuỗi/số đều khớp)', () {
    expect(apCanDecide(req, 21), isTrue);
    expect(apCanDecide(req, 22), isFalse); // đã duyệt
    expect(apCanDecide(req, 20), isFalse); // bước cũ
    expect(apCanDecide({...req, 'deleted_at': '2026-11-27'}, 21), isFalse);
    expect(apCanDecide({...req, 'status': 'approved'}, 21), isFalse);
  });

  test('apCanAttach: người gửi, đơn nháp/chờ duyệt, chưa xóa', () {
    expect(apCanAttach(req, 10), isTrue);
    expect(apCanAttach(req, 21), isFalse);
    expect(apCanAttach({...req, 'status': 'approved'}, 10), isFalse);
  });

  test('apValidate: lưu nháp chỉ cần tiêu đề; gửi kiểm trường bắt buộc + người duyệt tự chọn', () {
    final fields = [
      {'field_key': 'ly_do', 'label': 'Lý do', 'is_required': true},
      {'field_key': 'ghi_chu', 'label': 'Ghi chú', 'is_required': false},
    ];
    expect(apValidate(title: ' ', fields: fields, values: {}, submit: false), 'Hãy nhập tiêu đề.');
    expect(apValidate(title: 'A', fields: fields, values: {}, submit: false), isNull);
    expect(apValidate(title: 'A', fields: fields, values: {'ly_do': ''}, submit: true), 'Thiếu trường bắt buộc: Lý do');
    final steps = [
      {'step_id': 7, 'name': 'Chọn', 'approver_source': 'requester_pick'},
    ];
    expect(apValidate(title: 'A', fields: fields, values: {'ly_do': 'x'}, submit: true, previewSteps: steps), contains('Chọn'));
    expect(
      apValidate(
        title: 'A',
        fields: fields,
        values: {'ly_do': 'x'},
        submit: true,
        previewSteps: steps,
        picked: {
          '7': ['3'],
        },
      ),
      isNull,
    );
  });

  test('apFieldValue theo kiểu trường', () {
    expect(apFieldValue({'field_type': 'checkbox'}, true), 'Có');
    expect(apFieldValue({'field_type': 'text'}, ''), '—');
    expect(apFieldValue({'field_type': 'date'}, '2026-11-27'), '27/11/2026');
    expect(apFieldValue({'field_type': 'date_range'}, {'from': '2026-11-01', 'to': '2026-11-03'}), '01/11/2026 → 03/11/2026');
    expect(
      apFieldValue({
        'field_type': 'money',
        'config': {'currency': 'USD'},
      }, '12.5'),
      endsWith('USD'),
    );
  });

  test('apSlug bỏ dấu tiếng Việt → khóa a-z0-9_', () {
    expect(apSlug('Lý do nghỉ (ngày)'), 'ly_do_nghi_ngay');
    expect(apSlug('Đơn giá'), 'don_gia');
  });

  test('apBuilderError + apStepFromApi', () {
    final step = apStepFromApi({
      'name': 'TP',
      'approvers': [
        {'approver_type': 'user', 'approver_ref': 9},
      ],
      'condition_positions': [3],
    });
    expect((step['approvers'] as List).single['approver_ref'], '9');
    expect(step['condition_positions'], ['3']);
    expect(apBuilderError([], [step]), isNull);
    expect(
      apBuilderError([], [
        {...step, 'approvers': []},
      ]),
      contains('TP'),
    );
    expect(
      apBuilderError([
        {'label': 'A', 'field_key': ''},
      ], []),
      'Mỗi trường cần nhãn và khóa.',
    );
  });
}
