import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/menu_item.dart';

class MenuService {
  static const String _menuKey = 'vendor_menu_items';

  // Load menu items from SharedPreferences
  static Future<List<MenuItem>> loadMenuItems() async {
    final prefs = await SharedPreferences.getInstance();
    final String? menuJson = prefs.getString(_menuKey);

    if (menuJson == null) {
      // Return default mock data if nothing is saved
      return [
        MenuItem(
          id: 'm1',
          name: 'Classic Burger',
          description: 'Beef patty, lettuce, tomato, cheese',
          price: 8.99,
          imageUrl: '🍔',
          category: 'Burgers',
          isAvailable: true,
        ),
        MenuItem(
          id: 'm2',
          name: 'Double Cheese Burger',
          description: 'Two beef patties, extra cheese',
          price: 12.99,
          imageUrl: '🍔',
          category: 'Burgers',
          isAvailable: false,
        ),
        MenuItem(
          id: 'm3',
          name: 'French Fries',
          description: 'Crispy golden fries',
          price: 3.99,
          imageUrl: '🍟',
          category: 'Sides',
          isAvailable: true,
        ),
        MenuItem(
          id: 'm4',
          name: 'Cola',
          description: 'Chilled soda',
          price: 1.99,
          imageUrl: '🥤',
          category: 'Drinks',
          isAvailable: true,
        ),
      ];
    }

    final List<dynamic> decodedList = json.decode(menuJson);
    return decodedList.map((map) => MenuItem.fromMap(map)).toList();
  }

  // Save full list to SharedPreferences
  static Future<void> saveMenuItems(List<MenuItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    final String encodedList = json.encode(items.map((i) => i.toMap()).toList());
    await prefs.setString(_menuKey, encodedList);
  }

  // Add a single item and save
  static Future<void> addMenuItem(MenuItem item) async {
    final currentItems = await loadMenuItems();
    currentItems.add(item);
    await saveMenuItems(currentItems);
  }
}
