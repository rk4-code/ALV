*&---------------------------------------------------------------------*
*& Include ZSD_CIM_STATUS_REPORT_TOP
*&---------------------------------------------------------------------*

" SSCRFIELDS is the one TABLES statement still required: it gives the
" selection-screen function code in AT SELECTION-SCREEN.
TABLES sscrfields.

" Typed reference fields for SELECT-OPTIONS (replaces TABLES zsd_cil /
" zsd_manifest_l). DDIC reference keeps F4 help and conversion exits.
DATA: gv_matnr TYPE zsd_cil-matnr,
      gv_hbol  TYPE zsd_manifest_l-hbol.

*----------------------------------------------------------------------*
* Selection Screen
*----------------------------------------------------------------------*
SELECTION-SCREEN BEGIN OF BLOCK b1 WITH FRAME TITLE TEXT-001.
  SELECT-OPTIONS: so_matnr FOR gv_matnr,
                  so_hbol  FOR gv_hbol.
SELECTION-SCREEN END OF BLOCK b1.

SELECTION-SCREEN BEGIN OF BLOCK b2 WITH FRAME TITLE TEXT-002.
  PARAMETERS p_vari TYPE slis_vari.
SELECTION-SCREEN END OF BLOCK b2.
