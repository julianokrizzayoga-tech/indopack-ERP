# Kotlin tests → Dart tests

Generated 2026-10-22 by matching test names (Kotlin function name = Dart test name).

Ported: 151. Skipped with reason: 13. Not ported without reason: 0.

| Kotlin file | Test | Status | Dart file / reason |
|---|---|---|---|
| AutoIncrementModelTest | testAutoIncrementModelNumber_CollisionPrevention | ported | sync_stok_test.dart |
| BackupCloudTest | encryptedBackupRoundTripsAndRejectsTampering | ported | backup_test.dart |
| BackupHelperTest | testZipSlipWithDotDotIsRejected | ported | backup_test.dart |
| BackupHelperTest | testEntryStartingWithSlashIsRejected | ported | backup_test.dart |
| BackupHelperTest | testOldZipWithReceiptsOnlyRestoresSuccessfully | ported | backup_test.dart |
| BackupHelperTest | testBackupDoesNotFailWhenFoldersMissing | skipped | Android media folders; Flutter backup is a JSON of the local DB (backup_test.dart) |
| BusinessLogicAndValidationTest | testInvoiceSubtotalAndDiscountCalculation | ported | kotlin_logic_ported_test.dart |
| BusinessLogicAndValidationTest | testInvoiceWrongInputHandling | ported | kotlin_logic_ported_test.dart |
| BusinessLogicAndValidationTest | testPelunasanRequiresProofOfPayment | ported | kotlin_logic_ported_test.dart |
| BusinessLogicAndValidationTest | testDeadlineThresholdCalculations | skipped | tests a helper defined inside the Kotlin test file, not app code |
| BusinessLogicAndValidationTest | testDeadlineWrongDateFormatFallback | skipped | tests a helper defined inside the Kotlin test file, not app code |
| BusinessLogicAndValidationTest | testStockDeficitTriggersMakeToOrder | skipped | tests a helper defined inside the Kotlin test file; real MTO covered by deficitQtyUsesStockBeforeTheSale |
| BusinessLogicAndValidationTest | testInvoiceDeletionSafetyPolicy | skipped | tests a helper defined inside the Kotlin test file, not app code |
| ComprehensiveScenarioAuditTest | testSkenario1_SablonSatuWarnaDanDuaWarna | ported | kotlin_logic_ported_test.dart |
| ComprehensiveScenarioAuditTest | testSkenario2_AuditStokCupDanTutup | ported | kotlin_logic_ported_test.dart |
| ComprehensiveScenarioAuditTest | testSkenario2b_PesanCupDuaRibuTutupSeribuLimaRatus | ported | kotlin_logic_ported_test.dart |
| ComprehensiveScenarioAuditTest | testSkenario3_AlurDpDanPelunasanPiutang | ported | kotlin_logic_ported_test.dart |
| ComprehensiveScenarioAuditTest | testSkenario4_KontinuitasSaldoAwalPerBulan | ported | kotlin_logic_ported_test.dart |
| ComprehensiveScenarioAuditTest | testSkenario5_VerifikasiWarnaKuningSolidExcel | skipped | same check as testExportYellowColor (header solid #FFFF00) |
| DashboardMetricsCalculationTest | testDashboard7MetricsFormulas | ported | kotlin_logic_ported_test.dart |
| ExcelExportTest | testExportYellowColor | ported | kotlin_lain_port_test.dart |
| ExcelExportTest | testExportBukuKasYellowColor | skipped | same header style as testExportYellowColor |
| ImporMutasiBankTest | readsBcaStyleCsvWithCrDbAndNoYear | ported | kotlin_lain_port_test.dart |
| ImporMutasiBankTest | readsSeparateDebitCreditColumnsWithIndonesianNumbers | ported | kotlin_lain_port_test.dart |
| ImporMutasiBankTest | unknownFormatGivesNothingInsteadOfWrongData | ported | kotlin_lain_port_test.dart |
| JadwalProduksiTest | jamTaskIsScreeningPlusPrintingAndBowlIsSlower | ported | kotlin_lain_port_test.dart |
| JadwalProduksiTest | ownerScheduleFor21OctoberIsEightHoursOver | ported | kotlin_lain_port_test.dart |
| JadwalProduksiTest | bigOrderSpansWorkdaysAndSkipsWeekend | ported | kotlin_lain_port_test.dart |
| JadwalProduksiTest | overtimeAndExtraDaysChangeCapacity | ported | kotlin_lain_port_test.dart |
| JadwalProduksiTest | parsesAndFormatsSpecialHours | ported | kotlin_lain_port_test.dart |
| JadwalProduksiTest | noCapacityForAYearMeansNoFinishDate | ported | kotlin_lain_port_test.dart |
| MigrationTest | (20 tests) | skipped | Room/SQLite migration; Flutter uses Hive, no schema migrations |
| OcrReceiptParserTest | parsesIndonesianAndMbankingNumberFormats | ported | kotlin_lain_port_test.dart |
| OcrReceiptParserTest | readsNominalAndBankFromBcaMobileText | ported | kotlin_lain_port_test.dart |
| OcrSuratJalanParsingTest | testRealWorldSupplierDocumentParsing | skipped | OCR of supplier documents not built: owner decision |
| PenawaranHargaTest | lidIsListedUnderItsCupNotAsSeparateItem | ported | kotlin_lain_port_test.dart |
| PenawaranHargaTest | reminderSaysOverdueAndWhereToTransfer | ported | kotlin_lain_port_test.dart |
| PenawaranHargaTest | statementListsOpenInvoicesAndTotal | ported | kotlin_lain_port_test.dart |
| PenawaranHargaTest | phoneIsNormalisedForWa | ported | kotlin_lain_port_test.dart |
| RepositoryIntegrationTest | updatingProductKeepsItsStockHistory | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | updatingInvoiceKeepsItemsPaymentsAndSuratJalan | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | sufficientStockIsNotFlaggedAsDeficit | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | pairedLidLineDeductsStockButIsNotAProductionTask | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | lowMarginWaitsForOwnerThenStoresActualFifoCost | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | healthyMarginIsApprovedImmediately | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | transferWithoutProofIsRejectedButCashIsNot | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | invoiceAcceptsAtMostThreePaymentsAndTheThirdMustSettle | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | cancelAfterSablonScrapsPrintedCupsAndCountsTheLoss | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | rejectOnCompletingTaskCutsStockOnceAndCountsTheLoss | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | lastPurchasePricePerItemShowsPreviousPriceForTrend | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | extraDeliveryAddressIsSavedOnceAndUsedByTheOrder | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | belowMoqNeedsOwnerApprovalButLidWithoutMoqDoesNot | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | productionWaitsForDpUnlessOwnerAllowsTheCustomer | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | supplierCompareRanksBySameTypeLandedCost | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | finishedTaskCreatesSablonDebtOnceAndReopenCancelsIt | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | marketingFeeIsRecordedOnceWhenInvoiceIsPaidInFull | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | marketingFeeTiersFollowTheSheet | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | ownerCapitalIsNotCountedAsProfit | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | dueSummaryCountsDebtsDueSoonAndOverdueReceivables | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | returnCreditCanPayTheNextOrderWithoutCash | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | stockChangeIsMarkedSentAsADeltaOnce | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | overpaymentBecomesCustomerCredit | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | dpForPendingOrderIsCashAndBecomesCreditWhenRejected | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | stockCountShortageConsumesFifoAndIsALoss | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | printedReturnIsScrapNotStock | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | cancelledStockReturnsAtItsOriginalFifoCost | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | returnReducesUnpaidMarketingFee | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | deliveryCostIsLinkedToTheOrder | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | orderProfitUsesRealCosts | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | balanceSheetBalances | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | journalsBalanceAndFollowTheOrder | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | bundledLidCostIsPartOfCostOfGoods | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | masterListRowsUseRealCostsFromOrderJournals | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | financialReportsComeFromJournals | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | closedPeriodKeepsItsReports | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | assetsAreDepreciatedMonthly | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | homeListsOrdersWaitingForDp | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | restockSuggestionCountsOpenPurchaseOrders | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | finishingTaskStoresQcResult | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | designGalleryKeepsNewestCopyOfEachFile | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | logoBiggerThanPrintAreaIsFlagged | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | monthlyOrderProfitListSkipsCancelledOrders | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | prospectBecomesCustomerAndShowsFollowUp | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | oldMasterListImportsOnlyNewCustomers | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | countSessionAdjustsOnlyChangedProducts | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | bukuKasExportHasAccountantStatements | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | cancelledOrderIsReversedNotDeleted | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | changedSourcePostsReversalAndNewVersion | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | deficitQtyUsesStockBeforeTheSale | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | cancelTwiceRestoresStockOnceIncludingLid | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | cancellingPendingInvoiceDoesNotCreatePhantomStock | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | cancelIsBlockedWhileInvoiceHasNetPayment | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | approvingInvoiceAlsoDeductsLidAndFifo | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | paidOverdueInvoiceReleasesCreditLock | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | offlineNumbersWithUserCodeKeepTheSequence | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | officialNumberFallsBackToLocalWhenServerUnavailable | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | invoiceNumberRestartsEachMonth | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | finishingMtoTaskAddsDeficitToStock | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | draftHasNoSideEffectsUntilConfirmed | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | draftCanBeDeletedButConfirmedOrderCannot | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | unconfirmedDpIsNotCountedAsPaid | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | paymentOnDiscountedInvoiceCountsAsCashImmediately | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | paymentOnDraftIsRejected | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | payingDebtInInstallmentsRecordsCashAndClosesIt | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | debtCannotBeMarkedPaidOrDeletedWithoutCashTrail | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | internalTransferMovesBalanceWithoutCountingAsExpense | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | dashboardIgnoresCancelledAndDraftOrders | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | editingProductCannotChangeStock | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | newProductWithUsedCodeIsRejected | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | newProductOpeningStockGetsFifoBatchAndOwnType | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | productWithHistoryIsArchivedNotDeleted | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | productWithoutHistoryIsReallyDeleted | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | customerReturnOnPaidOrderBecomesCustomerCredit | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | returnFinishedLaterHasSameEffectAndIsFinal | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | receivingGoodsFromPoCountsStockAndDebtOnce | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | receivingLegacyPoRemovesItsUnpaidOrderTimeDebt | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | supplierDebtWaitsForInvoiceThenUsesInvoiceDateAndTerms | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | stockLeavesOnlyWhenTheDeliveryDepartsLikeOdoo | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | cancelBeforeShippingOnlyScrapsPrintedCups | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | returnBeforeShippingIsRefused | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | approvedWithoutOwnerApprovalIsFlagged | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | excelImportCanBeAPurchaseFromASupplier | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | customerCreditFollowsTheCustomerNotTheName | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | agedReceivablesGroupByDaysOverdue | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | importedBankStatementMatchesTransfersOnceAndSkipsCash | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | hppComesFromCustomerThenStandardAndCupCostAlwaysFromStock | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | recipeNoLongerOverwritesStockCostAndOldDataIsRepaired | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | orderSnapshotsTheCustomersOwnHpp | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | salesAnalysisPerCustomer | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | monthlyStockCountReminderClearsAfterASession | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | productionMaterialUsageGoesToCostOfGoods | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | purchaseMatchingFlagsShortDeliveryAndInvoiceDifference | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | slowMovingStockListsIdleGoods | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | finishedProductionConsumesRecipeMaterialsLikeOdooBom | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | suggestedPriceFromTargetMarginAndWarningWhenCostRises | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | productionScheduleCountsHoursAndChecksNewOrder | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | makingATaskUrgentShowsWhichOrdersBecomeLate | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | extraPrintedCupsAreKeptForTheSameCustomer | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | productionReportListsLateReasonsAndRejects | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | realSpeedComesFromRecentFinishedTasks | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | invoiceDefaultsComeFromCustomerHistory | ported | repository_kotlin_port_test.dart |
| RepositoryIntegrationTest | hppDefaultsUseSablonPartnerTariffAndCityAverageDelivery | ported | repository_kotlin_port_test.dart |
| SablonColorOptionTest | newColorIsAppendedActive | ported | kotlin_logic_ported_test.dart |
| SablonColorOptionTest | existingNameIsReactivatedNotDuplicated | ported | kotlin_logic_ported_test.dart |
| SuratJalanPdfDataTest | testSuratJalanDataStructure | skipped | Kotlin data-class field test; Flutter SJ data differs, the PDF itself is tested in pdf_generators_test.dart |
| SuratJalanPdfDataTest | testCourierPlatParsingLogic | ported | pdf_generators_test.dart |
| SyncStokTest | twoPhonesSellingOfflineDoNotOverwriteEachOther | ported | sync_stok_test.dart |
| SyncStokTest | newProductFromCloudTakesCloudStock | ported | sync_stok_test.dart |
| SyncStokTest | noPendingChangeMeansCloudValue | ported | sync_stok_test.dart |
| TampilanSnapshotTest | (2 tests) | skipped | Robolectric screenshots of Compose; Flutter equivalent is test/tampilan_test.dart |
| CashflowFinancialTest | testCashflowBalanceReconciliation | ported | kotlin_logic_ported_test.dart |
| CashflowFinancialTest | testCashBasisVsAccrualProfit | ported | kotlin_logic_ported_test.dart |
| SuratJalanWorkflowTest | testSuratJalanAutoGenerationNumber | ported | kotlin_logic_ported_test.dart |
| SuratJalanWorkflowTest | testSuratJalanDeliveryReceiptWorkflow | ported | kotlin_logic_ported_test.dart |
| MakeToOrderDeficitTest | testMakeToOrderDeficitTrigger | ported | kotlin_logic_ported_test.dart |
| MakeToOrderDeficitTest | testProductionTaskUrgencyPriority | ported | kotlin_logic_ported_test.dart |
| PaymentTermsAndCreditLockTest | testPaymentTermsDueDateCalculation | ported | kotlin_logic_ported_test.dart |
| PaymentTermsAndCreditLockTest | testRemainingAmountCalculation | ported | kotlin_logic_ported_test.dart |
| PaymentTermsAndCreditLockTest | testCreditLockLogic | ported | kotlin_logic_ported_test.dart |
| PaymentTermsAndCreditLockTest | testHardMoqValidation | skipped | tests a helper defined inside the Kotlin test file; real MOQ rule covered by belowMoqNeedsOwnerApprovalButLidWithoutMoqDoesNot |
| FifoAndBomTest | testFifoAllocationSequentialFromOldest | ported | kotlin_logic_ported_test.dart |
| FifoAndBomTest | testFifoWithDeficitMakeToOrder | skipped | tests MockBatch/simulateFifoDeduction defined inside the Kotlin test file; real FIFO covered by lowMarginWaitsForOwnerThenStoresActualFifoCost |
| FifoAndBomTest | testBomRecipeHppCalculation | ported | kotlin_logic_ported_test.dart |
| FifoAndBomTest | testStockMovementsMath | ported | kotlin_logic_ported_test.dart |
