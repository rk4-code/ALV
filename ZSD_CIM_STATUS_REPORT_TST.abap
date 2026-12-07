*&---------------------------------------------------------------------*
*& Include ZSD_CIM_STATUS_REPORT_TST
*& ABAP Unit tests (SE80 / ADT: Ctrl+Shift+F10). Not generated into
*& productive loads; they run only where ABAP Unit is enabled.
*& The service is tested in isolation via test doubles: no DB access,
*& no authority checks, no UI.
*&---------------------------------------------------------------------*

CLASS ltd_repository DEFINITION FINAL FOR TESTING.
  PUBLIC SECTION.
    INTERFACES lif_cim_repository.

    DATA: t_lines      TYPE lif_cim_types=>ty_t_invoice_line,
          t_manifests  TYPE lif_cim_types=>ty_t_manifest,
          t_transports TYPE lif_cim_types=>ty_t_transport,
          t_quantities TYPE lif_cim_types=>ty_t_gr_qty.
ENDCLASS.

CLASS ltd_repository IMPLEMENTATION.

  METHOD lif_cim_repository~select_invoice_lines.
    re_lines = t_lines.
  ENDMETHOD.

  METHOD lif_cim_repository~select_manifests.
    re_manifests = t_manifests.
  ENDMETHOD.

  METHOD lif_cim_repository~select_transport_records.
    re_transports = t_transports.
  ENDMETHOD.

  METHOD lif_cim_repository~select_received_quantities.
    " Behaves like the DB: returns only rows for the requested keys,
    " so the service's key building is verified as well.
    LOOP AT t_quantities ASSIGNING FIELD-SYMBOL(<w_quantity>).
      IF line_exists( im_keys[ mblnr = <w_quantity>-mblnr
                               ebeln = <w_quantity>-ebeln
                               ebelp = <w_quantity>-ebelp
                               matnr = <w_quantity>-matnr ] ).
        INSERT <w_quantity> INTO TABLE re_quantities.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.

CLASS ltd_authority DEFINITION FINAL FOR TESTING.
  PUBLIC SECTION.
    INTERFACES lif_authority_checker.

    DATA t_denied_plants TYPE SORTED TABLE OF ekpo-werks WITH UNIQUE KEY table_line.
ENDCLASS.

CLASS ltd_authority IMPLEMENTATION.

  METHOD lif_authority_checker~is_plant_authorized.
    re_authorized = xsdbool( NOT line_exists( t_denied_plants[ table_line = im_werks ] ) ).
  ENDMETHOD.

ENDCLASS.

CLASS ltc_cim_status_service DEFINITION FINAL FOR TESTING
  RISK LEVEL HARMLESS
  DURATION SHORT.

  PRIVATE SECTION.
    CONSTANTS: c_ci_no   TYPE zsd_cil-ci_no VALUE '1000000001',
               c_ebeln   TYPE ekpo-ebeln    VALUE '4500000001',
               c_matnr   TYPE zsd_cil-matnr VALUE 'MAT1',
               c_mblnr_1 TYPE mseg-mblnr    VALUE '5000000001',
               c_mblnr_2 TYPE mseg-mblnr    VALUE '5000000002'.

    DATA: rf_cut        TYPE REF TO lcl_cim_status_service,
          rf_repository TYPE REF TO ltd_repository,
          rf_authority  TYPE REF TO ltd_authority,
          rf_selection  TYPE REF TO lcl_selection.

    METHODS:
      setup,
      given_line
        IMPORTING im_ci_lno TYPE zsd_cil-ci_lno DEFAULT '1'
                  im_ebelp  TYPE ekpo-ebelp     DEFAULT '00010'
                  im_werks  TYPE ekpo-werks     DEFAULT '1000'
                  im_umrez  TYPE ekpo-umrez     DEFAULT 1
                  im_umren  TYPE ekpo-umren     DEFAULT 1,
      get_single_row
        RETURNING VALUE(re_output) TYPE lif_cim_types=>ty_s_output,

      empty_selection_is_rejected     FOR TESTING,
      no_lines_raises_warning         FOR TESTING,
      received_qty_nets_reversals     FOR TESTING,
      material_doc_counted_once       FOR TESTING,
      unauthorized_plant_removed      FOR TESTING,
      all_unauthorized_raises_error   FOR TESTING,
      po_qty_converted_to_base_unit   FOR TESTING,
      manifest_data_is_mapped         FOR TESTING.
ENDCLASS.

CLASS ltc_cim_status_service IMPLEMENTATION.

  METHOD setup.
    rf_repository = NEW #( ).
    rf_authority  = NEW #( ).
    rf_cut        = NEW #( im_repository = rf_repository
                           im_authority  = rf_authority ).
    rf_selection  = NEW #( im_r_matnr = VALUE #( ( sign = 'I' option = 'EQ' low = c_matnr ) ) ).
  ENDMETHOD.

  METHOD given_line.
    INSERT VALUE #( ci_no    = c_ci_no
                    ci_lno   = im_ci_lno
                    ebeln    = c_ebeln
                    ebelp    = im_ebelp
                    matnr    = c_matnr
                    meins    = 'EA'
                    zqty     = 10
                    price    = 5
                    werks    = im_werks
                    po_menge = 20
                    umrez    = im_umrez
                    umren    = im_umren
                    lifnr    = 'VENDOR1'
                    waers    = 'USD' ) INTO TABLE rf_repository->t_lines.
  ENDMETHOD.

  METHOD get_single_row.
    TRY.
        DATA(t_output) = rf_cut->get_status( rf_selection ).
      CATCH lcx_cim_report INTO DATA(rf_error).
        cl_abap_unit_assert=>fail( msg = rf_error->get_text( ) ).
    ENDTRY.
    cl_abap_unit_assert=>assert_equals( act = lines( t_output ) exp = 1 ).
    re_output = t_output[ 1 ].
  ENDMETHOD.

  METHOD empty_selection_is_rejected.
    TRY.
        rf_cut->get_status( NEW #( ) ).
        cl_abap_unit_assert=>fail( msg = 'Empty selection must raise LCX_CIM_REPORT' ).
      CATCH lcx_cim_report INTO DATA(rf_error).
        cl_abap_unit_assert=>assert_equals( act = rf_error->severity
                                            exp = lcx_cim_report=>c_severity-error ).
    ENDTRY.
  ENDMETHOD.

  METHOD no_lines_raises_warning.
    TRY.
        rf_cut->get_status( rf_selection ).
        cl_abap_unit_assert=>fail( msg = 'No data must raise LCX_CIM_REPORT' ).
      CATCH lcx_cim_report INTO DATA(rf_error).
        cl_abap_unit_assert=>assert_equals( act = rf_error->severity
                                            exp = lcx_cim_report=>c_severity-warning ).
    ENDTRY.
  ENDMETHOD.

  METHOD received_qty_nets_reversals.
    given_line( ).
    rf_repository->t_transports = VALUE #(
      ( ci_no = c_ci_no ci_lno = '1' mblnr = c_mblnr_1 transportid = 'T1' price = 5 )
      ( ci_no = c_ci_no ci_lno = '1' mblnr = c_mblnr_2 transportid = 'T2' price = 4 ) ).
    rf_repository->t_quantities = VALUE #(
      ( mblnr = c_mblnr_1 ebeln = c_ebeln ebelp = '00010' matnr = c_matnr menge = 8 )
      ( mblnr = c_mblnr_2 ebeln = c_ebeln ebelp = '00010' matnr = c_matnr menge = -3 )
      " Other PO item in the same material document: must be ignored
      ( mblnr = c_mblnr_1 ebeln = c_ebeln ebelp = '00020' matnr = c_matnr menge = 99 ) ).

    DATA(w_output) = get_single_row( ).

    cl_abap_unit_assert=>assert_equals( act = w_output-rec_qty         exp = CONV mseg-menge( 5 ) ).
    cl_abap_unit_assert=>assert_equals( act = w_output-pend_rec_qty    exp = CONV ekpo-menge( 15 ) ).
    cl_abap_unit_assert=>assert_equals( act = w_output-inv_val         exp = CONV ekpo-netwr( 50 ) ).
    " 5 * 8 + 4 * (-3)
    cl_abap_unit_assert=>assert_equals( act = w_output-tot_inv_val_rec exp = CONV ekpo-netwr( 28 ) ).
    cl_abap_unit_assert=>assert_equals( act = w_output-transportid     exp = CONV zmm_tr_rec-transportid( 'T1' ) ).
  ENDMETHOD.

  METHOD material_doc_counted_once.
    given_line( ).
    " Two transport records point to the same material document
    rf_repository->t_transports = VALUE #(
      ( ci_no = c_ci_no ci_lno = '1' mblnr = c_mblnr_1 transportid = 'T1' price = 5 )
      ( ci_no = c_ci_no ci_lno = '1' mblnr = c_mblnr_1 transportid = 'T1' price = 5 ) ).
    rf_repository->t_quantities = VALUE #(
      ( mblnr = c_mblnr_1 ebeln = c_ebeln ebelp = '00010' matnr = c_matnr menge = 8 ) ).

    DATA(w_output) = get_single_row( ).

    cl_abap_unit_assert=>assert_equals( act = w_output-rec_qty         exp = CONV mseg-menge( 8 ) ).
    cl_abap_unit_assert=>assert_equals( act = w_output-tot_inv_val_rec exp = CONV ekpo-netwr( 40 ) ).
  ENDMETHOD.

  METHOD unauthorized_plant_removed.
    given_line( im_ci_lno = '1' im_ebelp = '00010' im_werks = '1000' ).
    given_line( im_ci_lno = '2' im_ebelp = '00020' im_werks = '2000' ).
    INSERT CONV ekpo-werks( '2000' ) INTO TABLE rf_authority->t_denied_plants.

    DATA(w_output) = get_single_row( ).

    cl_abap_unit_assert=>assert_equals( act = w_output-ebelp exp = CONV ekpo-ebelp( '00010' ) ).
  ENDMETHOD.

  METHOD all_unauthorized_raises_error.
    given_line( ).
    INSERT CONV ekpo-werks( '1000' ) INTO TABLE rf_authority->t_denied_plants.

    TRY.
        rf_cut->get_status( rf_selection ).
        cl_abap_unit_assert=>fail( msg = 'Missing authorization must raise LCX_CIM_REPORT' ).
      CATCH lcx_cim_report INTO DATA(rf_error).
        cl_abap_unit_assert=>assert_equals( act = rf_error->severity
                                            exp = lcx_cim_report=>c_severity-error ).
    ENDTRY.
  ENDMETHOD.

  METHOD po_qty_converted_to_base_unit.
    " 20 cartons of 12 pieces = 240 pieces
    given_line( im_umrez = 12 im_umren = 1 ).

    DATA(w_output) = get_single_row( ).

    cl_abap_unit_assert=>assert_equals( act = w_output-po_qty       exp = CONV ekpo-menge( 240 ) ).
    cl_abap_unit_assert=>assert_equals( act = w_output-pend_rec_qty exp = CONV ekpo-menge( 240 ) ).
  ENDMETHOD.

  METHOD manifest_data_is_mapped.
    given_line( ).
    rf_repository->t_manifests = VALUE #( ( ci = c_ci_no mbol = 'MBOL1' hbol = 'HBOL1' ) ).

    DATA(w_output) = get_single_row( ).

    cl_abap_unit_assert=>assert_equals( act = w_output-mbol  exp = CONV zsd_manifest_l-mbol( 'MBOL1' ) ).
    cl_abap_unit_assert=>assert_equals( act = w_output-hbol  exp = CONV zsd_manifest_l-hbol( 'HBOL1' ) ).
    cl_abap_unit_assert=>assert_equals( act = w_output-lifnr exp = CONV ekko-lifnr( 'VENDOR1' ) ).
  ENDMETHOD.

ENDCLASS.

CLASS ltc_selection DEFINITION FINAL FOR TESTING
  RISK LEVEL HARMLESS
  DURATION SHORT.

  PRIVATE SECTION.
    METHODS:
      empty_when_no_criteria   FOR TESTING,
      hbol_alone_is_sufficient FOR TESTING.
ENDCLASS.

CLASS ltc_selection IMPLEMENTATION.

  METHOD empty_when_no_criteria.
    cl_abap_unit_assert=>assert_true( NEW lcl_selection( )->is_empty( ) ).
  ENDMETHOD.

  METHOD hbol_alone_is_sufficient.
    DATA(rf_selection) = NEW lcl_selection(
      im_r_hbol = VALUE #( ( sign = 'I' option = 'EQ' low = 'HBOL1' ) ) ).

    cl_abap_unit_assert=>assert_false( rf_selection->is_empty( ) ).
    TRY.
        rf_selection->validate( ).
      CATCH lcx_cim_report.
        cl_abap_unit_assert=>fail( msg = 'HBOL-only selection must be valid' ).
    ENDTRY.
  ENDMETHOD.

ENDCLASS.
