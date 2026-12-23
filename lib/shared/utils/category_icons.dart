import 'package:flutter/material.dart';

/// Semantic icon mapping for expense and income categories.
class CategoryIcons {
  CategoryIcons._();

  static const Map<String, IconData> selectableIcons = {
    'restaurant': Icons.restaurant_rounded,
    'cafe': Icons.local_cafe_rounded,
    'commute': Icons.directions_transit_rounded,
    'shopping': Icons.shopping_bag_rounded,
    'daily': Icons.shopping_basket_rounded,
    'entertainment': Icons.movie_rounded,
    'study': Icons.menu_book_rounded,
    'medical': Icons.local_hospital_rounded,
    'housing': Icons.home_rounded,
    'travel': Icons.flight_rounded,
    'fitness': Icons.fitness_center_rounded,
    'digital': Icons.devices_rounded,
    'pet': Icons.pets_rounded,
    'gift': Icons.card_giftcard_rounded,
    'salary': Icons.payments_rounded,
    'parttime': Icons.work_outline_rounded,
    'bonus': Icons.emoji_events_rounded,
    'reimburse': Icons.receipt_rounded,
    'other': Icons.category_rounded,
  };

  static const List<(List<String>, IconData)> _keywordRules = [
    (['餐饮', '饭', '餐', '外卖', '食', '零食', '烧烤', '火锅'], Icons.restaurant_rounded),
    (['咖啡', '奶茶', '饮', '茶'], Icons.local_cafe_rounded),
    (['交通', '车', '地铁', '公交', '打车', '高铁', '油', '停车'], Icons.directions_transit_rounded),
    (['购物', '服饰', '衣', '鞋', '包', '美妆', '淘宝', '京东'], Icons.shopping_bag_rounded),
    (['日用', '超市', '生活', '百货', '买菜'], Icons.shopping_basket_rounded),
    (['娱乐', '电影', '游戏', 'KTV', '音乐', '订阅'], Icons.movie_rounded),
    (['学习', '书', '课程', '培训', '教育', '考试'], Icons.menu_book_rounded),
    (['医疗', '药', '医院', '看病', '体检', '医保'], Icons.local_hospital_rounded),
    (['住房', '房租', '水电', '物业', '房贷', '宽带', '燃气'], Icons.home_rounded),
    (['旅行', '旅游', '机票', '酒店', '出差'], Icons.flight_rounded),
    (['健身', '运动', '瑜伽', '球'], Icons.fitness_center_rounded),
    (['数码', '手机', '电脑', '电子', '话费', '通讯'], Icons.devices_rounded),
    (['宠物', '猫', '狗'], Icons.pets_rounded),
    (['礼', '人情', '红包', '送礼'], Icons.card_giftcard_rounded),
    (['工资', '薪', '月薪', '发薪'], Icons.payments_rounded),
    (['兼职', '外快', '副业', '劳务'], Icons.work_outline_rounded),
    (['奖金', '年终', '分红', '奖励'], Icons.emoji_events_rounded),
    (['报销', '退款', '返现', '理赔'], Icons.receipt_rounded),
  ];

  static IconData resolve({String? iconKey, String? name, String? type}) {
    if (iconKey != null) {
      final matched = selectableIcons[iconKey];
      if (matched != null) return matched;
    }

    final trimmed = name?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      for (final rule in _keywordRules) {
        for (final keyword in rule.$1) {
          if (trimmed.contains(keyword)) return rule.$2;
        }
      }
    }

    return type == 'income'
        ? Icons.south_west_rounded
        : Icons.north_east_rounded;
  }
}
