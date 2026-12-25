import 'package:flutter/material.dart';

// Labels copied from the TT Stock demo.
const reasons = {
  'sale': 'ຂາຍ',
  'internal_use': 'ໃຊ້ພາຍໃນ',
  'damaged': 'ເສຍຫາຍ',
  'expired': 'ໝົດອາຍຸ',
  'return_supplier': 'ສົ່ງຄືນຜູ້ສະໜອງ',
  'other': 'ອື່ນໆ',
};

const Map<String, List<String>> moveTypes = {
  'purchase_in': ['ຊື້ເຂົ້າ', 'in'],
  'receive': ['ຮັບເຂົ້າ', 'in'],
  'issue_out': ['ເອົາອອກ', 'out'],
  'issue': ['ເອົາອອກ', 'out'],
  'transfer_out': ['ໂອນອອກ', 'tr'],
  'transfer_in': ['ໂອນເຂົ້າ', 'in'],
  'opening': ['ຍອດຍົກມາ', ''],
};

const Map<String, List<String>> transferStatus = {
  'in_transit': ['ລະຫວ່າງທາງ', 'tr'],
  'received': ['ຮັບແລ້ວ', 'in'],
  'cancelled': ['ຍົກເລີກ', 'out'],
  'canceled': ['ຍົກເລີກ', 'out'],
};

const roleNames = {
  'admin': 'ຜູ້ດູແລລະບົບ',
  'manager': 'ຜູ້ຈັດການສາຂາ',
  'warehouse': 'ພະນັກງານຄັງ',
};

class MenuItemDef {
  final String key, label;
  final IconData icon;
  final List<String> need; // any-of permissions; empty = always shown
  const MenuItemDef(this.key, this.label, this.icon, [this.need = const []]);
}

class MenuGroup {
  final String? title;
  final List<MenuItemDef> items;
  const MenuGroup(this.title, this.items);
}

// Same groups and permission rules as the demo's side menu.
const menuGroups = <MenuGroup>[
  MenuGroup(null, [
    MenuItemDef('dash', 'ພາບລວມ', Icons.dashboard_outlined, ['REPORT_VIEW']),
  ]),
  MenuGroup('ສະຕັອກ (Stock)', [
    MenuItemDef('stock', 'ສະຕັອກ', Icons.inventory_2_outlined, ['STOCK_VIEW']),
    MenuItemDef('bins', 'ບ່ອນເກັບ', Icons.warehouse_outlined, ['MENU_BINS']),
  ]),
  MenuGroup('ທຸລະກຳ (Transaction)', [
    MenuItemDef('recv', 'ຮັບເຂົ້າ', Icons.download_outlined, ['RECEIVE']),
    MenuItemDef('issue', 'ເອົາອອກ', Icons.upload_outlined, ['ISSUE']),
    MenuItemDef('wdcheck', 'ກວດເອກະສານເບີກ', Icons.fact_check_outlined,
        ['MENU_WDCHECK']),
    MenuItemDef('rqall', 'ຄຳຂໍອາໄຫຼ່ທຸກສາຂາ', Icons.inbox_outlined,
        ['MENU_RQALL']),
    MenuItemDef('rqbr', 'ຄຳຂໍລະຫວ່າງສາຂາ ທັງໝົດ', Icons.compare_arrows,
        ['MENU_RQBR']),
    MenuItemDef('trf', 'ໂອນສາຂາ', Icons.swap_horiz,
        ['TRANSFER_SEND', 'TRANSFER_RECEIVE']),
    MenuItemDef('req', 'ຂໍອາໄຫຼ່', Icons.move_to_inbox_outlined,
        ['MENU_REQ']),
    MenuItemDef('hist', 'ປະຫວັດ', Icons.history, ['MENU_HIST']),
  ]),
  MenuGroup('ຈັດຊື້ (Purchasing)', [
    MenuItemDef('plans', 'ແຜນຈັດຊື້', Icons.assignment_outlined, ['PO_MANAGE']),
    MenuItemDef(
        'vendors', 'Vendor', Icons.local_shipping_outlined, ['PO_MANAGE']),
  ]),
  MenuGroup('ສິນຄ້າ (Product)', [
    MenuItemDef('prod', 'ສິນຄ້າ', Icons.sell_outlined, ['MENU_PROD']),
    MenuItemDef('brand', 'BRAND', Icons.business_outlined, ['PRODUCT_MANAGE']),
    MenuItemDef('model', 'MODEL', Icons.build_outlined, ['PRODUCT_MANAGE']),
    MenuItemDef('ser', 'Serial', Icons.qr_code_2, ['MENU_SER']),
  ]),
  MenuGroup('ຕູ້ ATM (ATM)', [
    MenuItemDef('atms', 'ຕູ້ ATM', Icons.atm, ['MENU_ATMS']),
    MenuItemDef('atmmoves', 'ຄຳຂໍຍ້າຍຕູ້', Icons.drive_file_move_outlined,
        ['ATM_MOVE', 'ATM_MOVE_APPROVE']),
    MenuItemDef(
        'terms', 'Terminal', Icons.memory, ['MENU_TERMS']),
    MenuItemDef('actrep', 'Activity Report', Icons.fact_check_outlined,
        ['MENU_ACTREP']),
    MenuItemDef(
        'ttypes', 'ປະເພດ Terminal', Icons.category_outlined, ['MENU_TTYPES']),
  ]),
  MenuGroup('ຜູ້ໃຊ້ ແລະ ສາຂາ (Admin)', [
    MenuItemDef('users', 'ຜູ້ໃຊ້', Icons.group_outlined, ['USER_MANAGE']),
    MenuItemDef('roles', 'ບົດບາດ (Role)', Icons.badge_outlined, ['ROLE_MANAGE']),
    MenuItemDef(
        'funcs', 'ຟັງຊັນ (Function)', Icons.key_outlined, ['ROLE_MANAGE']),
    MenuItemDef('branches', 'ສາຂາ', Icons.apartment_outlined, ['BRANCH_MANAGE']),
  ]),
];

String labelOf(String key) {
  for (final g in menuGroups) {
    for (final i in g.items) {
      if (i.key == key) return i.label;
    }
  }
  return key;
}

// Lao names of permission codes, copied from the demo (used on role/user permission pickers).
const permLabels = {
  'STOCK_VIEW': 'ເບິ່ງສະຕັອກ',
  'RECEIVE': 'ຮັບເຂົ້າ',
  'ISSUE': 'ເອົາອອກ',
  'TRANSFER_SEND': 'ສົ່ງໂອນ',
  'TRANSFER_RECEIVE': 'ຮັບເຄື່ອງໂອນ',
  'REQUEST_SEND': 'ຂໍອາໄຫຼ່ (ສົ່ງຄຳຂໍ)',
  'REQUEST_APPROVE': 'ຂໍອາໄຫຼ່ (ອະນຸມັດ)',
  'STOCK_COUNT': 'ນັບສະຕັອກ',
  'PO_MANAGE': 'ໃບສັ່ງຊື້ / ແຜນຈັດຊື້',
  'REPORT_VIEW': 'ເບິ່ງລາຍງານ/ປະຫວັດ',
  'USER_MANAGE': 'ຈັດການຜູ້ໃຊ້/ສິດ',
  'BRANCH_MANAGE': 'ຈັດການສາຂາ',
  'PRODUCT_MANAGE': 'ຈັດການສິນຄ້າ',
  'BIN_MANAGE': 'ຈັດການບ່ອນເກັບ',
  'SERIAL_MANAGE': 'ຈັດການ Serial',
  'ROLE_MANAGE': 'ຈັດການບົດບາດ/ຟັງຊັນ',
  'ATM_MANAGE': 'ຈັດການຕູ້ ATM / Terminal',
  'ATM_MOVE': 'ຍ້າຍຕູ້ ATM (ສ້າງ / ແກ້ໄຂ / ຍົກເລີກຄຳຂໍ)',
  'ATM_MOVE_APPROVE': 'ຍ້າຍຕູ້ ATM (ອະນຸມັດ / ປະຕິເສດ - HQ)',
  'WD_S2': 'ໃບເບີກ ຂັ້ນ 2: ສ້າງ / ອັບເອກະສານທີ່ເຊັນ',
  'WD_S3': 'ໃບເບີກ ຂັ້ນ 3: ອະນຸມັດ / ບໍ່ອະນຸມັດ',
  'WD_S4': 'ໃບເບີກ ຂັ້ນ 4: ຮັບເຄື່ອງ',
  'WD_S5': 'ໃບເບີກ ຂັ້ນ 5: ຕິດຕັ້ງ',
  'WD_S6': 'ໃບເບີກ ຂັ້ນ 6: ສົ່ງອາໄຫຼ່ຄືນ',
  'WD_S7': 'ໃບເບີກ ຂັ້ນ 7: HQ ຮັບຄືນ / ປິດເຄດ',
};

/// One row of the role permission table: which API permission codes the
/// View / Edit / Delete boxes switch. Empty list = not applicable.
class PermPage {
  final String label;
  final List<String> view, edit, del;
  const PermPage(this.label,
      {this.view = const [], this.edit = const [], this.del = const []});
}

const permPages = <PermPage>[
  PermPage('ເມນູ: ຕັ້ງຄ່າ Server', view: ['MENU_SERVER']),
  PermPage('ເມນູ: ປະຫວັດ', view: ['MENU_HIST']),
  PermPage('ເມນູ: Serial', view: ['MENU_SER']),
  PermPage('ເມນູ: Activity Report', view: ['MENU_ACTREP']),
  PermPage('ເມນູ: ປະເພດ Terminal', view: ['MENU_TTYPES']),
  PermPage('ເມນູ: ບ່ອນເກັບ', view: ['MENU_BINS']),
  PermPage('ເມນູ: ກວດເອກະສານເບີກ', view: ['MENU_WDCHECK']),
  PermPage('ເມນູ: ຄຳຂໍອາໄຫຼ່ທຸກສາຂາ', view: ['MENU_RQALL']),
  PermPage('ເມນູ: ຄຳຂໍລະຫວ່າງສາຂາ', view: ['MENU_RQBR']),
  PermPage('ເມນູ: ຂໍອາໄຫຼ່', view: ['MENU_REQ']),
  PermPage('ເມນູ: ສິນຄ້າ', view: ['MENU_PROD']),
  PermPage('ເມນູ: ຕູ້ ATM', view: ['MENU_ATMS']),
  PermPage('ເມນູ: Terminal', view: ['MENU_TERMS']),
  PermPage('ພາບລວມ / ປະຫວັດ', view: ['REPORT_VIEW']),
  PermPage('ຖ່າຍຮູບເລກຕູ້ ATM', view: ['CAMERA_VIEW']),
  PermPage('ຄາດການຊື້ອາໄຫຼ່', view: ['FORECAST_VIEW']),
  PermPage('ຄົ້ນຫາ', view: ['SEARCH_VIEW']),
  PermPage('ງົບປະມານ', view: ['BUDGET_VIEW'], edit: ['BUDGET_EDIT'], del: ['BUDGET_DELETE']),
  PermPage('ຕັ້ງຄ່າ Barcode', view: ['BARCODE_VIEW']),
  PermPage('1 · ລາຍງານສະຕັອກ', view: ['RPT_STOCK']),
  PermPage('2 · ຕູ້ ATM ທີ່ປ່ຽນອາໄຫຼ່', view: ['RPT_ATM']),
  PermPage('3 · ລາຍງານໂອນອາໄຫຼ່', view: ['RPT_TRANSFER']),
  PermPage('4 · ລາຍງານການນຳໃຊ້ອາໄຫຼ່', view: ['RPT_USAGE']),
  PermPage('5 · ລາຍງານລາຄາອາໄຫຼ່', view: ['RPT_PRICE']),
  PermPage('6 · ລາຍງານອາໄຫຼ່ (PO)', view: ['RPT_PO']),
  PermPage('ສະຕັອກ / ສິນຄ້າ / Serial / ຕູ້ ATM', view: ['STOCK_VIEW']),
  PermPage('ຮັບເຂົ້າ', edit: ['RECEIVE']),
  PermPage('ເອົາອອກ', edit: ['ISSUE']),
  PermPage('ໃບເບີກ ຂັ້ນ 2: ສ້າງ / ອັບເອກະສານທີ່ເຊັນ', edit: ['WD_S2']),
  PermPage('ໃບເບີກ ຂັ້ນ 3: ອະນຸມັດ / ບໍ່ອະນຸມັດ', edit: ['WD_S3']),
  PermPage('ໃບເບີກ ຂັ້ນ 4: ຮັບເຄື່ອງ', edit: ['WD_S4']),
  PermPage('ໃບເບີກ ຂັ້ນ 5: ຕິດຕັ້ງ', edit: ['WD_S5']),
  PermPage('ໃບເບີກ ຂັ້ນ 6: ສົ່ງອາໄຫຼ່ຄືນ', edit: ['WD_S6']),
  PermPage('ໃບເບີກ ຂັ້ນ 7: HQ ຮັບຄືນ / ປິດເຄດ', edit: ['WD_S7']),
  PermPage('ໂອນສາຂາ (ສົ່ງ / ຍົກເລີກ)', edit: ['TRANSFER_SEND']),
  PermPage('ໂອນສາຂາ (ຮັບເຄື່ອງ)', edit: ['TRANSFER_RECEIVE']),
  PermPage('ຂໍອາໄຫຼ່ (ສົ່ງຄຳຂໍ)', edit: ['REQUEST_SEND']),
  PermPage('ຂໍອາໄຫຼ່ (ອະນຸມັດ)', edit: ['REQUEST_APPROVE']),
  PermPage('ນັບສະຕັອກ', edit: ['STOCK_COUNT']),
  PermPage('ສິນຄ້າ / BRAND / MODEL / ປະເພດ',
      edit: ['PRODUCT_MANAGE'], del: ['PRODUCT_MANAGE']),
  PermPage('Serial', edit: ['SERIAL_MANAGE'], del: ['SERIAL_MANAGE']),
  PermPage('ບ່ອນເກັບ', edit: ['BIN_MANAGE'], del: ['BIN_MANAGE']),
  PermPage('ແຜນຈັດຊື້ / Vendor',
      view: ['PO_MANAGE'], edit: ['PO_MANAGE'], del: ['PO_MANAGE']),
  PermPage('ຕູ້ ATM / Terminal / ສ້ອມ',
      view: ['ATM_MANAGE'], edit: ['ATM_MANAGE'], del: ['ATM_MANAGE']),
  PermPage('ຍ້າຍຕູ້ ATM (ສ້າງ / ແກ້ໄຂ / ຍົກເລີກຄຳຂໍ)', edit: ['ATM_MOVE']),
  PermPage('ຍ້າຍຕູ້ ATM (ອະນຸມັດ / ປະຕິເສດ - HQ)', edit: ['ATM_MOVE_APPROVE']),
  PermPage('ສາຂາ',
      view: ['BRANCH_MANAGE'], edit: ['BRANCH_MANAGE'], del: ['BRANCH_MANAGE']),
  PermPage('ຜູ້ໃຊ້',
      view: ['USER_MANAGE'], edit: ['USER_MANAGE'], del: ['USER_MANAGE']),
  PermPage('ບົດບາດ / ຟັງຊັນ',
      view: ['ROLE_MANAGE'], edit: ['ROLE_MANAGE'], del: ['ROLE_MANAGE']),
];
