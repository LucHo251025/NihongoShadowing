import 'package:flutter/material.dart';

enum RoleplayScenarioCategory {
  daily('Đời sống'),
  travel('Di chuyển'),
  work('Công việc'),
  service('Dịch vụ');

  const RoleplayScenarioCategory(this.label);
  final String label;
}

class RoleplayScenario {
  final String id;
  final String title;
  final String subtitle;
  final RoleplayScenarioCategory category;
  final RoleplayScenarioStudy study;
  final String context;
  final IconData icon;

  const RoleplayScenario({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.study,
    required this.context,
    required this.icon,
  });
}

class RoleplayScenarioStudy {
  const RoleplayScenarioStudy({
    required this.level,
    required this.location,
    required this.learner,
    required this.partner,
    required this.persona,
    this.image,
    required this.objectives,
    required this.words,
    required this.grammar,
    required this.opener,
    required this.alternateOpener,
    this.plainOpener,
    this.plainAlternateOpener,
  });

  final String level;
  final String location;
  final String learner;
  final String partner;
  final String persona;
  final String? image;
  final List<String> objectives;
  final List<(String, String, String)> words;
  final List<(String, String)> grammar;
  final String opener;
  final String alternateOpener;

  /// Plain-form (普通形) openers. Left null for service roles, where staff
  /// keep polite speech even when the learner practises plain form.
  final String? plainOpener;
  final String? plainAlternateOpener;

  String openingLine({required bool reversed, required String mode}) {
    final plain = mode == 'plain';
    if (reversed) {
      return plain ? plainAlternateOpener ?? alternateOpener : alternateOpener;
    }
    return plain ? plainOpener ?? opener : opener;
  }
}

const roleplayScenarios = [
  RoleplayScenario(
    id: 'cafe',
    title: 'Tại quán cà phê',
    subtitle: 'Gọi món và trò chuyện với nhân viên',
    context: 'Bạn đang gọi đồ uống và món ăn tại một quán cà phê ở Nhật.',
    icon: Icons.local_cafe_rounded,
    category: RoleplayScenarioCategory.daily,
    study: RoleplayScenarioStudy(
      level: 'N4',
      location: 'Quán cà phê · Shibuya',
      learner: 'Khách gọi món',
      partner: 'Nhân viên quán',
      persona: 'Yuki',
      image: 'roleplay_cafe.jpg',
      objectives: [
        'Gọi đồ uống và chọn kích cỡ bằng tiếng Nhật.',
        'Trả lời khi được hỏi uống tại quán hay mang đi.',
      ],
      words: [
        ('持ち帰り', 'もちかえり', 'Mang đi'),
        ('店内', 'てんない', 'Tại quán'),
        ('注文', 'ちゅうもん', 'Gọi món'),
      ],
      grammar: [('〜をお願いします', 'Dùng khi gọi món hoặc đưa ra yêu cầu.')],
      opener: 'いらっしゃいませ。ご注文はお決まりですか？',
      alternateOpener: 'すみません、アイスラテを一つお願いします。',
    ),
  ),
  RoleplayScenario(
    id: 'interview',
    title: 'Phỏng vấn xin việc',
    subtitle: 'Giới thiệu bản thân và trả lời câu hỏi',
    context: 'Bạn đang tham gia buổi phỏng vấn xin việc bằng tiếng Nhật.',
    icon: Icons.work_outline_rounded,
    category: RoleplayScenarioCategory.work,
    study: RoleplayScenarioStudy(
      level: 'N3',
      location: 'Phòng họp công nghệ · Tokyo',
      learner: 'Ứng viên',
      partner: 'Người phỏng vấn',
      persona: 'Yamada-san (HR)',
      image: 'roleplay_interview.jpg',
      objectives: [
        'Giới thiệu bản thân bằng kính ngữ phù hợp với buổi phỏng vấn.',
        'Trình bày lý do ứng tuyển và kinh nghiệm làm việc.',
        'Trả lời tự nhiên khi được hỏi thêm về điểm mạnh.',
      ],
      words: [
        ('志望動機', 'しぼうどうき', 'Lý do ứng tuyển'),
        ('実務経験', 'じつむけいけん', 'Kinh nghiệm thực tế'),
        ('強み', 'つよみ', 'Điểm mạnh'),
      ],
      grammar: [
        ('〜た経験があります', 'Diễn đạt kinh nghiệm đã có.'),
        ('〜と考えております', 'Trình bày suy nghĩ một cách trang trọng.'),
      ],
      opener: '本日はお越しいただきありがとうございます。まず、簡単に自己紹介をお願いできますか。',
      alternateOpener: '本日は面接の機会をいただき、ありがとうございます。',
    ),
  ),
  RoleplayScenario(
    id: 'casual',
    title: 'Trò chuyện thường ngày',
    subtitle: 'Làm quen và nói về sở thích',
    context:
        'Hai người vừa làm quen và đang trò chuyện về cuộc sống, sở thích.',
    icon: Icons.chat_bubble_outline_rounded,
    category: RoleplayScenarioCategory.daily,
    study: RoleplayScenarioStudy(
      level: 'N5',
      location: 'Buổi gặp mặt',
      learner: 'Người mới làm quen',
      partner: 'Người bạn mới',
      persona: 'Haru',
      objectives: [
        'Giới thiệu sở thích và tiếp nối câu chuyện bằng một câu hỏi.'
      ],
      words: [('趣味', 'しゅみ', 'Sở thích'), ('休日', 'きゅうじつ', 'Ngày nghỉ')],
      grammar: [('〜が好きです', 'Nói một điều bạn yêu thích.')],
      opener: 'はじめまして！趣味は何ですか？',
      alternateOpener: 'はじめまして！休みの日は何をしますか？',
      plainOpener: 'はじめまして！趣味は何？',
      plainAlternateOpener: 'はじめまして！休みの日は何してる？',
    ),
  ),
  RoleplayScenario(
    id: 'taxi',
    title: 'Đi taxi',
    subtitle: 'Nói điểm đến và hỏi thông tin chuyến đi',
    context: 'Bạn đi taxi ở Nhật và cần nói điểm đến, hỏi thời gian đến nơi.',
    icon: Icons.local_taxi_rounded,
    category: RoleplayScenarioCategory.travel,
    study: RoleplayScenarioStudy(
      level: 'N5',
      location: 'Taxi · Tokyo',
      learner: 'Hành khách',
      partner: 'Tài xế taxi',
      persona: 'Sato-san',
      objectives: ['Nói địa điểm đến và hỏi thời gian di chuyển.'],
      words: [('駅', 'えき', 'Nhà ga'), ('目的地', 'もくてきち', 'Điểm đến')],
      grammar: [('〜までお願いします', 'Yêu cầu đi đến một địa điểm.')],
      opener: 'こんにちは。どちらまで行きますか？',
      alternateOpener: 'すみません、東京駅までお願いします。',
    ),
  ),
  RoleplayScenario(
    id: 'restaurant',
    title: 'Gọi món ở nhà hàng',
    subtitle: 'Hỏi món, chọn phần ăn và thanh toán',
    context:
        'Bạn đang dùng bữa tại một nhà hàng Nhật và cần gọi món, nói yêu cầu của mình.',
    icon: Icons.restaurant_rounded,
    category: RoleplayScenarioCategory.daily,
    study: RoleplayScenarioStudy(
      level: 'N5',
      location: 'Nhà hàng · Osaka',
      learner: 'Thực khách',
      partner: 'Nhân viên nhà hàng',
      persona: 'Aoi',
      objectives: ['Gọi món và hỏi món được đề xuất.'],
      words: [('伝票', 'でんぴょう', 'Hóa đơn'), ('おすすめ', 'おすすめ', 'Món đề xuất')],
      grammar: [('〜をください', 'Dùng để yêu cầu món.')],
      opener: 'いらっしゃいませ。お飲み物は何になさいますか？',
      alternateOpener: 'すみません、おすすめの料理は何ですか？',
    ),
  ),
  RoleplayScenario(
    id: 'clothes',
    title: 'Mua quần áo',
    subtitle: 'Hỏi kích cỡ, thử đồ và đổi màu',
    context:
        'Bạn đang tìm quần áo và muốn hỏi nhân viên về kích cỡ, màu sắc và phòng thử.',
    icon: Icons.checkroom_rounded,
    category: RoleplayScenarioCategory.daily,
    study: RoleplayScenarioStudy(
      level: 'N4',
      location: 'Cửa hàng quần áo · Harajuku',
      learner: 'Khách mua đồ',
      partner: 'Nhân viên cửa hàng',
      persona: 'Mika',
      objectives: ['Hỏi kích cỡ còn hàng và xin thử đồ.'],
      words: [('試着', 'しちゃく', 'Thử đồ'), ('色', 'いろ', 'Màu sắc')],
      grammar: [('〜てもいいですか', 'Dùng để xin phép làm gì.')],
      opener: 'いらっしゃいませ。どのような服をお探しですか？',
      alternateOpener: 'このシャツを試着してもいいですか？',
    ),
  ),
  RoleplayScenario(
    id: 'station',
    title: 'Hỏi đường ở ga',
    subtitle: 'Tìm tuyến tàu và sân ga',
    context:
        'Bạn đang ở một ga lớn tại Tokyo và cần hỏi đường tới sân ga hoặc tuyến tàu cần đi.',
    icon: Icons.train_rounded,
    category: RoleplayScenarioCategory.travel,
    study: RoleplayScenarioStudy(
      level: 'N4',
      location: 'Ga Shinjuku · Tokyo',
      learner: 'Hành khách',
      partner: 'Nhân viên nhà ga',
      persona: 'Kenta',
      objectives: ['Hỏi sân ga và xác nhận điểm chuyển tàu.'],
      words: [('乗り換え', 'のりかえ', 'Chuyển tàu'), ('改札', 'かいさつ', 'Cổng soát vé')],
      grammar: [('〜へはどう行けばいいですか', 'Hỏi cách đi đến một nơi.')],
      opener: 'こんにちは。どちらまで行かれますか？',
      alternateOpener: 'すみません、渋谷へはどの電車に乗ればいいですか？',
    ),
  ),
  RoleplayScenario(
    id: 'hotel',
    title: 'Nhận phòng khách sạn',
    subtitle: 'Xác nhận đặt phòng và giờ trả phòng',
    context:
        'Bạn đến quầy lễ tân để nhận phòng, hỏi về bữa sáng và giờ trả phòng.',
    icon: Icons.hotel_rounded,
    category: RoleplayScenarioCategory.travel,
    study: RoleplayScenarioStudy(
      level: 'N4',
      location: 'Quầy lễ tân · Kyoto',
      learner: 'Khách lưu trú',
      partner: 'Lễ tân',
      persona: 'Nao',
      objectives: ['Xác nhận tên đặt phòng và hỏi giờ trả phòng.'],
      words: [('予約', 'よやく', 'Đặt trước'), ('朝食', 'ちょうしょく', 'Bữa sáng')],
      grammar: [('〜は何時までですか', 'Hỏi hạn giờ.')],
      opener: 'いらっしゃいませ。ご予約のお名前をお願いします。',
      alternateOpener: 'こんばんは。予約したグエンです。チェックインをお願いします。',
    ),
  ),
  RoleplayScenario(
    id: 'pharmacy',
    title: 'Tại hiệu thuốc',
    subtitle: 'Mô tả triệu chứng và hỏi cách dùng',
    context:
        'Bạn đang ở hiệu thuốc tại Nhật và cần mô tả triệu chứng, hỏi hướng dẫn sử dụng bằng tiếng Nhật.',
    icon: Icons.local_pharmacy_rounded,
    category: RoleplayScenarioCategory.service,
    study: RoleplayScenarioStudy(
      level: 'N4',
      location: 'Hiệu thuốc · Tokyo',
      learner: 'Khách mua thuốc',
      partner: 'Dược sĩ',
      persona: 'Misaki',
      objectives: ['Mô tả triệu chứng và hỏi lại hướng dẫn sử dụng.'],
      words: [('症状', 'しょうじょう', 'Triệu chứng'), ('食後', 'しょくご', 'Sau bữa ăn')],
      grammar: [('〜が痛いです', 'Nói vị trí bị đau.')],
      opener: 'こんにちは。今日はどうされましたか？',
      alternateOpener: 'すみません、喉が痛いのですが、相談できますか？',
    ),
  ),
  RoleplayScenario(
    id: 'post',
    title: 'Gửi bưu kiện',
    subtitle: 'Hỏi phí gửi và thời gian giao',
    context:
        'Bạn mang một bưu kiện đến bưu điện để hỏi các cách gửi và thời gian dự kiến đến nơi.',
    icon: Icons.local_post_office_rounded,
    category: RoleplayScenarioCategory.service,
    study: RoleplayScenarioStudy(
      level: 'N4',
      location: 'Bưu điện · Yokohama',
      learner: 'Người gửi',
      partner: 'Nhân viên bưu điện',
      persona: 'Jun',
      objectives: ['Hỏi giá gửi và xác nhận thời gian giao dự kiến.'],
      words: [
        ('荷物', 'にもつ', 'Bưu kiện, hành lý'),
        ('送料', 'そうりょう', 'Phí vận chuyển')
      ],
      grammar: [('〜まで何日かかりますか', 'Hỏi mất bao nhiêu ngày để đến nơi.')],
      opener: 'いらっしゃいませ。このお荷物はどちらへ送りますか？',
      alternateOpener: 'この荷物を大阪まで送りたいです。送料はいくらですか？',
    ),
  ),
  RoleplayScenario(
    id: 'first_day',
    title: 'Ngày đầu đi làm',
    subtitle: 'Chào đồng nghiệp và hỏi quy trình',
    context:
        'Bạn vừa vào công ty Nhật và cần giới thiệu mình, hỏi cách báo cáo và xin trợ giúp khi cần.',
    icon: Icons.badge_rounded,
    category: RoleplayScenarioCategory.work,
    study: RoleplayScenarioStudy(
      level: 'N3',
      location: 'Văn phòng · Tokyo',
      learner: 'Nhân viên mới',
      partner: 'Đồng nghiệp hướng dẫn',
      persona: 'Akira',
      objectives: ['Giới thiệu bản thân và hỏi về quy trình làm việc.'],
      words: [('担当', 'たんとう', 'Phụ trách'), ('報告', 'ほうこく', 'Báo cáo')],
      grammar: [('〜ていただけますか', 'Nhờ ai làm gì một cách lịch sự.')],
      opener: '今日からよろしくお願いします。まず、職場を案内しましょうか？',
      alternateOpener: '本日からお世話になります。最初に何をすればよろしいでしょうか？',
    ),
  ),
  RoleplayScenario(
    id: 'appointment',
    title: 'Đổi lịch hẹn qua điện thoại',
    subtitle: 'Xin đổi giờ và xác nhận lịch mới',
    context:
        'Bạn gọi đến văn phòng đối tác để đổi lịch hẹn, đề xuất thời gian khác và xác nhận lại lịch.',
    icon: Icons.phone_in_talk_rounded,
    category: RoleplayScenarioCategory.work,
    study: RoleplayScenarioStudy(
      level: 'N3',
      location: 'Cuộc gọi công việc',
      learner: 'Người đặt hẹn',
      partner: 'Nhân viên phụ trách lịch',
      persona: 'Reina',
      objectives: ['Xin đổi lịch lịch sự và nhắc lại thời gian đã chốt.'],
      words: [('日程', 'にってい', 'Lịch trình'), ('変更', 'へんこう', 'Thay đổi')],
      grammar: [('〜に変更していただけますか', 'Nhờ đổi sang một thời điểm khác.')],
      opener: 'お電話ありがとうございます。ご予約の変更でしょうか？',
      alternateOpener: 'お世話になっております。明日の打ち合わせの日程を変更していただけますか？',
    ),
  ),
];
