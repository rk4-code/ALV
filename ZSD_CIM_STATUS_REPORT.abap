*&---------------------------------------------------------------------*
*& Report ZSD_CIM_STATUS_REPORT
*& T-Code: ZSD_CIM_STATUS
*& Description: Commercial Invoice Manifest Status Report
*& Target Release: ECC 6.0 EHP8 (SAP_BASIS 750 - AnyDB)
*&---------------------------------------------------------------------*
REPORT zsd_cim_status_report.

*----------------------------------------------------------------------*
* Includes
*----------------------------------------------------------------------*
INCLUDE zsd_cim_status_report_top. " Selection Screen
INCLUDE zsd_cim_status_report_cls. " Local Class Definition & Implementation

*----- I N I T I A L I Z A T I O N -----*
INITIALIZATION.
  lcl_cim_status_report=>get_instance( )->set_default_layout( ).

*----- F 4   F O R   L A Y O U T   V A R I A N T -----*
AT SELECTION-SCREEN ON VALUE-REQUEST FOR p_vari.
  lcl_cim_status_report=>get_instance( )->f4_layout( ).

*----- A T   S E L E C T I O N   S C R E E N -----*
AT SELECTION-SCREEN.
  lcl_cim_status_report=>get_instance( )->validate_selection( ).

*----- S T A R T   O F   S E L E C T I O N -----*
START-OF-SELECTION.
  lcl_cim_status_report=>get_instance( )->run( ).
