/// English pilot strings are separate from widgets for later localisation.
abstract final class S {
  static const supplierOpening = 'Original supplier balance';
  static const supplierOpeningHelp =
      'Enter the balance carried into Munshi. This records no payment, stock or revenue. An opening is allowed only before account activity.';
  static const supplierOpeningBlocked =
      'Account activity is already recorded. An original opening is unavailable; later fixes require a separate reviewed correction.';
  static const supplierOpeningPosition = 'Opening position';
  static const supplierOpeningBalanced = 'No previous balance';
  static const supplierOpeningAmount = 'Amount (Rs)';
  static const supplierOpeningDate = 'Cutover date (YYYY-MM-DD)';
  static const supplierOpeningNote = 'Opening evidence / note';
  static const supplierOpeningInvalid =
      'Enter an exact supported amount, date and note.';
  static const supplierOpeningReview = 'Review supplier opening';
  static const supplierOpeningSave = 'Approve and save opening';
  static const supplierOpeningSaved = 'Supplier opening saved';
  static const supplierOpeningFailed =
      'Opening could not be saved. Check the limit, PIN and current supplier activity. Reopen this review to resolve an uncertain result.';
  static const supplierOpeningPin = 'Your PIN';
  static const supplierOpeningCancel = 'Cancel reviewed draft';
  static const supplierOpeningDone = 'Done';
  static const supplierOpeningLimit = 'Supplier opening limits';
  static const supplierOpeningLimitHelp =
      'Admin reviews a maximum opening amount for each role. The same maximum applies to payable and advance. No limit is enabled by default.';
  static const supplierOpeningNoLimit =
      'An Admin must review an opening limit for your role before entry.';
  static const supplierOpeningMax = 'Maximum opening amount (Rs)';
  static const supplierOpeningRole = 'Role';
  static const supplierOpeningReviewLimit = 'Review limit';
  static const supplierOpeningSaveLimit = 'Save reviewed limit';
  static const supplierOpeningLimitSaved = 'Reviewed maximum (Rs)';
  static String supplierOpeningPositionLabel(String position) =>
      switch (position) {
        'payable' => supplierPayable,
        'advance' => supplierAdvance,
        _ => supplierOpeningBalanced,
      };
  static const purchaseSourceAdd = 'Add purchase source';
  static const purchaseSourceReview = 'Review purchase source';
  static const purchaseSourceSave = 'Save purchase source';
  static const purchaseSourceSaved = 'Purchase source saved';
  static const purchaseSourceHelp =
      'Record the order or supplier invoice. Accept goods separately when they arrive.';
  static const purchaseSourceReference = 'Supplier reference';
  static const purchaseSourceDate = 'Source date (YYYY-MM-DD)';
  static const purchaseSourceTotal = 'Total source cost (Rs)';
  static const purchaseSourceFailed =
      'The source could not be saved or loaded. Check the details and reopen the review to resolve an uncertain save.';
  static const purchaseSourceInvalid = 'Enter a valid value.';
  static const purchaseSourceBaseUnit = 'Base unit';
  static const purchaseSourceLegacyUnit = 'Base unit from the current product';
  static const addSupplier = 'Add supplier';
  static const supplierIdentityOnly =
      'Create a supplier identity only. Opening balances, stock and payments are entered separately.';
  static const supplierCreateName = 'Supplier name';
  static const supplierNameRequired =
      'Enter a supplier name (1–160 characters, no control characters).';
  static const supplierReviewName = 'Review supplier';
  static const supplierConfirmCreate = 'Create supplier';
  static const supplierSaved = 'Supplier saved';
  static const supplierCreateFailed =
      'Supplier could not be saved. Retry keeps the reviewed request. Reopen Add supplier to resolve an uncertain result.';
  static const supplierCreateCancel = 'Cancel reviewed draft';
  static const supplierCreateDone = 'Done';
  static const supplierSavedHelp =
      'The identity is saved. No opening balance, stock or payment was created.';
  static const suppliers = 'Suppliers';
  static const supplierSearch = 'Supplier name or ID';
  static const supplierFind = 'Search suppliers';
  static const supplierEmpty = 'No recorded suppliers match this search.';
  static const supplierName = 'Supplier';
  static const supplierId = 'Supplier ID';
  static const supplierAmount = 'Amount (Rs)';
  static const supplierStatus = 'Position';
  static const supplierPayable = 'Payable';
  static const supplierAdvance = 'Advance / recoverable';
  static const supplierBalanced = 'Balanced';
  static const supplierBalance = 'Current recorded balance';
  static const supplierView = 'View account';
  static const supplierFailed =
      'Supplier records could not be verified. Check the source records before continuing.';
  static const supplierChecked = 'Checked at (UTC)';
  static const supplierFirst = 'First suppliers';
  static const supplierNext = 'Next suppliers';
  static const supplierLedger = 'Recorded account entries';
  static const supplierChanges = 'Change (Rs)';
  static const supplierDate = 'Business date';
  static const supplierRole = 'Entry';
  static const supplierReference = 'Source reference';
  static const supplierActor = 'Actor';
  static const supplierLatest = 'Latest entries / refresh';
  static const supplierOlder = 'Older entries';
  static const supplierSources = 'Purchase sources';
  static const supplierProduct = 'Product';
  static const supplierOrdered = 'Source quantity';
  static const supplierAccepted = 'Accepted';
  static const supplierNotAccepted = 'Not yet accepted';
  static const supplierUnit = 'Base unit (current product)';
  static const supplierSourceCost = 'Source total (Rs)';
  static const supplierAcceptedCost = 'Accepted cost / charge (Rs)';
  static const supplierViewReceipts = 'View receipts';
  static const supplierOlderSources = 'Older purchase sources';
  static const supplierNoEntries = 'No account entries recorded.';
  static const supplierNoSources = 'No purchase sources recorded.';
  static const supplierSourceHelp =
      'Saving a purchase source creates no stock or supplier charge. Only accepted goods create a charge. Not yet accepted is not a payable or a claim classification.';
  static const supplierBalanceHelp =
      'Positive means payable; negative means advance or recoverable. Payments reduce the running account once. These pages show current records, not an issued statement for a selected period.';
  static const supplierReceipts = 'Accepted receipts';
  static const supplierNoReceipts = 'No goods accepted from this source.';
  static const supplierQuantity = 'Quantity';
  static const supplierCost = 'Recorded cost (Rs)';
  static const supplierLatestReceipts = 'Latest receipts / refresh';
  static const supplierOlderReceipts = 'Older receipts';
  static const supplierBack = 'Back to suppliers';
  static const supplierBackAccount = 'Back to supplier account';
  static String supplierEntryRole(String role) => switch (role) {
    'opening' => 'Previous balance',
    'charge' => 'Accepted receipt',
    'receipt' => 'On-account payment',
    _ => role,
  };
  static const stockLoss = 'Stock loss';
  static const stockLossHelp =
      'Record actual damaged, spoiled or missing goods. Review the inventory cost before saving. Supplier reimbursement is separate.';
  static const stockLossFailed =
      'Stock loss could not be saved. Check the reviewed limit, product, quantity and cost. Retry uses the same request.';
  static const stockLossQuantity = 'Quantity';
  static const stockLossUnit = 'Unit';
  static const stockLossCost = 'Loss at recorded cost (Rs)';
  static const stockLossDate = 'Loss date (YYYY-MM-DD)';
  static const stockLossNote = 'Loss note';
  static const stockLossInvalid = 'Enter an exact supported value.';
  static const stockLossReview = 'Review stock loss';
  static const stockLossSave = 'Approve and save loss';
  static const stockLossSaved = 'Stock loss saved';
  static const stockLossCancel = 'Cancel reviewed draft';
  static const stockLossDone = 'Done';
  static const stockLossPin = 'Your PIN';
  static const stockLossLimit = 'Stock-loss limits';
  static const stockLossLimitHelp =
      'Admin reviews a maximum total cost per loss for each role. No limit is enabled by default.';
  static const stockLossNoLimit =
      'An Admin must review a stock-loss limit for your role before entry.';
  static const stockLossMax = 'Maximum cost per loss (Rs)';
  static const stockLossRole = 'Role';
  static const stockLossReviewLimit = 'Review limit';
  static const stockLossSaveLimit = 'Save reviewed limit';
  static const stockLossLimitSaved = 'Reviewed maximum (Rs)';
  static const lossNoStock = 'No saleable stock is available for this loss.';
  static const lossReason = 'Loss reason';
  static const lossRemainingQuantity = 'Quantity after loss';
  static const lossRemainingValue = 'Cost after loss (Rs)';
  static const lossDamaged = 'Damaged';
  static const lossSpoiled = 'Spoiled';
  static const lossMissing = 'Missing';
  static String lossReasonLabel(String reason) => switch (reason) {
    'damaged' => lossDamaged,
    'spoiled' => lossSpoiled,
    'missing' => lossMissing,
    _ => reason,
  };
  static const stockOpening = 'Opening stock';
  static const stockOpeningHelp =
      'Enter the stock already held at cutover. Total cost must come from your records. This creates no sale, cash movement or supplier balance.';
  static const stockOpeningFailed =
      'Opening stock could not be saved. Check the reviewed limit, product, quantity and cost. Retry uses the same request.';
  static const stockOpeningQuantity = 'Quantity';
  static const stockOpeningUnit = 'Unit';
  static const stockOpeningCost = 'Total evidenced cost (Rs)';
  static const stockOpeningDate = 'Cutover date (YYYY-MM-DD)';
  static const stockOpeningNote = 'Cost evidence / opening note';
  static const stockOpeningInvalid = 'Enter an exact supported value.';
  static const stockOpeningReview = 'Review opening stock';
  static const stockOpeningSave = 'Approve and save opening';
  static const stockOpeningSaved = 'Opening stock saved';
  static const stockOpeningCancel = 'Cancel reviewed draft';
  static const stockOpeningDone = 'Done';
  static const stockOpeningPin = 'Your PIN';
  static const stockOpeningLimit = 'Opening-stock limits';
  static const stockOpeningLimitHelp =
      'Admin reviews a maximum total cost per opening for each role. No limit is enabled by default.';
  static const stockOpeningNoLimit =
      'An Admin must review an opening-stock limit for your role before entry.';
  static const stockOpeningMax = 'Maximum cost per opening (Rs)';
  static const stockOpeningRole = 'Role';
  static const stockOpeningReviewLimit = 'Review limit';
  static const stockOpeningSaveLimit = 'Save reviewed limit';
  static const stockOpeningLimitSaved = 'Reviewed maximum (Rs)';
  static const stockReview = 'Stock review';
  static const stockFailed =
      'Stock could not be verified. Reconcile the recorded movements before continuing.';
  static const stockAsOf = 'Checked at (UTC)';
  static const stockCost = 'Recorded cost (Rs)';
  static const stockBucket = 'Stock';
  static const stockQuantity = 'Quantity';
  static const stockChange = 'Quantity change';
  static const stockCostChange = 'Cost change (Rs)';
  static const stockSaleable = 'Saleable';
  static const stockQuarantine = 'Quarantine';
  static const stockDate = 'Business date';
  static const stockSource = 'Source';
  static const stockMovement = 'Movement';
  static const stockActor = 'Actor';
  static const stockHasMovements =
      'Movements are recorded. An original opening is no longer available.';
  static const stockNoMovements =
      'No movements recorded. Opening stock has not been entered.';
  static const stockFirst = 'Latest movements / refresh';
  static const stockNext = 'Older movements';
  static const backProducts = 'Back to products';
  static const savedPrices = 'Saved price';
  static const priceHelp =
      'This changes the price suggested for future bills. Existing bills, costs and stock value stay as recorded.';
  static const priceRate = 'Rate (Rs)';
  static const priceUnit = 'Unit';
  static const priceReason = 'Reason for changing the saved price';
  static const priceReview = 'Review saved price';
  static const priceSave = 'Save future price';
  static const priceSaved = 'Saved price changed';
  static const priceCurrent = 'Current';
  static const pricePrevious = 'Previous';
  static const priceNew = 'New';
  static const priceNotSet = 'Not set';
  static const priceHistory = 'Price history (Rs)';
  static const priceOld = 'Old rate';
  static const priceNewRate = 'New rate';
  static const priceOldUnit = 'Old unit';
  static const priceNewUnit = 'New unit';
  static const priceActor = 'Changed by';
  static const priceTime = 'Entered (UTC)';
  static const priceReasonShort = 'Reason';
  static const priceInvalid =
      'Enter a positive price with at most two decimal places, within the supported range.';
  static const priceUnitRequired = 'Choose the unit this price applies to.';
  static const priceReasonRequired =
      'Enter a reason, up to 500 characters, without control characters.';
  static const priceFailed =
      'Price change was not confirmed. The price, product or access may have changed. Reopen Saved price to check the exact result, or cancel an unposted review and review again.';
  static const priceCancel = 'Cancel this price review';
  static const priceDone = 'Done';
  static const optionalTemplate = 'Optional item template';
  static const template = 'Template';
  static const noTemplate = 'Custom item — no template';
  static const templateHelp =
      'A template suggests measurement only. Enter the actual product name and confirm how you sell it.';
  static const templateSealed = 'Sealed pack or individual item';
  static const templateWeight = 'Loose goods by weight';
  static const templateVolume = 'Loose goods by volume';
  static const useTemplateUnit = 'Use suggested measurement';
  static const keepTemplateUnit = 'Keep my measurement';
  static const dismissTemplate = 'Dismiss suggestion';
  static const templateReference = 'Template reference';
  static const templateChoice =
      'Choose whether to use the suggestion before reviewing.';
  static String templateName(String id) => switch (id) {
    'sealed-item' => templateSealed,
    'loose-weight' => templateWeight,
    'loose-volume' => templateVolume,
    _ => id,
  };
  static const catalogueMetadata = 'Categories and barcodes';
  static const manageProduct = 'Manage';
  static const metadataHelp =
      'Create a category, or select a product from Products to add its category or barcode.';
  static const metadataAction = 'Action';
  static const createCategory = 'Create category';
  static const assignCategory = 'Set initial category';
  static const linkBarcode = 'Link unused barcode';
  static const categoryName = 'Category name';
  static const category = 'Category';
  static const barcode = 'Barcode';
  static const noCategory = 'No category assigned';
  static const noBarcodes = 'No barcodes linked';
  static const metadataReview = 'Review catalogue change';
  static const metadataConfirm = 'Save catalogue change';
  static const metadataSaved = 'Catalogue change saved';
  static const metadataDone = 'Done';
  static const metadataCancel = 'Cancel this review';
  static const metadataFailed =
      'Could not finish this catalogue change. A category name or barcode may already be in use, or access may have changed. Your review is kept; reopen Categories and barcodes to check the result.';
  static const barcodeHelp =
      'Keep leading zeroes and letter case. Use 1–128 printable characters without spaces. A barcode cannot be reassigned.';
  static const barcodeInvalid =
      'Enter 1–128 printable characters without spaces.';
  static const categoryRequired = 'Choose a category.';
  static const addProduct = 'Add product';
  static const productIdentityOnly =
      'Save the product name and how it is measured. Stock and selling price are entered separately.';
  static const productUnit = 'Measurement';
  static const productPieces = 'Pieces (pc) — sealed packs or individual items';
  static const productWeight = 'Weight — base unit g (1 kg = 1,000 g)';
  static const productVolume = 'Volume — base unit ml (1 L = 1,000 ml)';
  static const reviewProduct = 'Review product';
  static const saveProduct = 'Save product';
  static const productSaved = 'Product saved';
  static const productSavedHelp =
      'The product is in your catalogue. No stock, cost or selling price was created.';
  static const productFailed =
      'Could not finish the product action. Your reviewed request is kept; retry or reopen Add product to check its saved result.';
  static const productNameInvalid =
      'Enter a product name, up to 160 characters, without control characters.';
  static const productUnitRequired = 'Choose pieces, weight or volume.';
  static const cancelProduct = 'Cancel this draft';
  static const productDone = 'Done — show products';
  static const products = 'Products';
  static const productSearch = 'Search product name or ID';
  static const productEmpty = 'No matching products.';
  static const productReadOnly =
      'Product list only. Product creation, prices and stock entry are still in development.';
  static const productName = 'Product';
  static const productId = 'ID';
  static const baseUnit = 'Base unit';
  static const searchProducts = 'Search';
  static const nextProducts = 'Next page';
  static const firstProducts = 'First page';
  static const catalogueFailed =
      'Could not load products. Unlock again if your session has ended.';
  static const appearanceUnsaved =
      'Appearance could not be read or saved. Light/dark changes may apply only to this session; shop records are unaffected.';
  static const restore = 'Restore a verified backup';
  static const restoreFolder = 'Existing backup folder (absolute path)';
  static const restoreReason = 'Reason for restoring';
  static const restoreReview = 'Review exact backup';
  static const restoreConfirm = 'Confirm database restore';
  static const restorePin = 'Fresh Admin PIN';
  static const restoreConsequences =
      'This replaces active records with the selected backup. Sales and other records after that backup will leave the active database. A verified safety copy is retained. You must unlock again afterward.';
  static const restoreRepairOff =
      'Missing or corrupt active data requires separate assistance. Repair through this app is disabled.';
  static const restoreHash = 'Selected database SHA-256';
  static const restoreCreated = 'Backup created (UTC)';
  static const restoreHistory = 'Saved restore reviews and outcomes';
  static const restoreUnposted =
      'No terminal outcome. Create a new review before another attempt.';
  static const restoreInstalled = 'Installed. This request cannot run again.';
  static const restoreRolledBack =
      'Rolled back. A new review is required to restore.';
  static const restoreSaved =
      'Restore installed. Unlock, then open Backups → Restore to check the saved outcome. Issue a fresh recovery code; previous codes are invalid.';
  static const restoreCheck =
      'Restore was not confirmed here. Unlock and check saved restore outcomes before trying a new review.';
  static const restoreFailed =
      'Review was not accepted. Check your Admin session, reason and exact current-version backup folder; investigate pending recovery or cleanup before retrying.';
  static const cleanupReview = 'Review local cleanup';
  static const cleanupIntro =
      'Only the exact local copies below will be deleted. Newest, recent, pending and unknown material is protected. External copies are untouched. Automatic pruning remains off.';
  static const cleanupConfirm = 'Confirm local cleanup';
  static const cleanupFailed =
      'Cleanup could not be confirmed. Recheck backups or generate a new review. Interrupted work will roll back or finish according to its saved commit.';
  static const cleanupAttention =
      'Local backup cleanup needs Admin attention. Existing material was preserved where recovery could not safely finish.';
  static const cleanupDone =
      'Local cleanup completed. Protected backups and audit records were retained.';
  static String cleanupCount(int count) => '$count exact local backup copies';
  static String cleanupPolicy(int latest, int days) =>
      'Keeps at least $latest verified local copies and the last $days days, with recovery protections.';
  static const retention = 'Retention preview';
  static const retentionHelp =
      'Preview only. These values do not save a policy or delete backups.';
  static const retentionLatest = 'Keep latest verified copies per location';
  static const retentionDays = 'Keep copies newer than (days)';
  static const retentionGenerate = 'Generate preview';
  static const retentionFailed =
      'Preview could not be completed. No backup was deleted.';
  static const retentionCandidate = 'Candidate';
  static const retentionKeep = 'Keep';
  static const retentionSource = 'Location';
  static const retentionBackup = 'Backup';
  static const retentionTime = 'Verified (UTC)';
  static const retentionResult = 'Result';
  static const retentionReason = 'Reason';
  static const retentionNotVerified = 'Not verified';
  static const retentionLocal = 'Local';
  static const retentionExternal = 'Destination';
  static const retentionOperational = 'Recovery / application';
  static const retentionBack = 'Back to backups';
  static String retentionSummary(int candidates, int latest, int days) =>
      '$candidates ${candidates == 1 ? 'candidate' : 'candidates'} · Preview keeps at least $latest verified copies per location and the last $days days. Nothing was deleted.';
  static String retentionReasonText(String value) => switch (value) {
    'candidate' =>
      'Older verified copy beyond this preview’s age and count limits.',
    'newest' =>
      'Newest verified copies and the backup for this app version are protected.',
    'recent' => 'Inside the proposed age window.',
    'pending' =>
      'Referenced by pending work or the current destination success.',
    'future' => 'Future verification date; check the clock.',
    'invalid' =>
      'Validation or provenance mismatch; preserved for investigation.',
    'unproven' => 'No matching completed verification evidence.',
    'unknown' => 'Unknown or partial material is preserved.',
    'noCurrent' => 'No verified backup for this app version in this location.',
    'operational' =>
      'Active data, security and recovery material are excluded.',
    'pendingRecovery' => 'Recovery is pending; all copies are protected.',
    'externalUnavailable' =>
      'Destination unavailable or review required; nothing there is a candidate.',
    'externalMetadataBlocked' =>
      'Destination provenance needs investigation; copies are protected.',
    _ => 'Metadata needs investigation; copies are protected.',
  };
  static const external = 'External destination copies';
  static const externalHelp =
      'Choose an existing folder on the intended backup drive. Copies run daily while Munshi is open, including while locked. Missing media is reported; snapshots are retained.';
  static const externalEnable = 'Enable daily destination copy';
  static const externalPath = 'Existing destination folder (absolute path)';
  static const externalSave = 'Save destination';
  static const externalCopy = 'Copy and verify now';
  static const externalSaved = 'Destination configuration saved.';
  static const externalVerified =
      'Destination copy restored and verified in isolation.';
  static const externalFailed =
      'Destination copy was not confirmed. Check the drive and destination identity, then retry.';
  static const externalUncertified =
      'Destination copies are configured. Physical drive separation has not been certified.';
  static const externalQualification =
      'Path and copy tests do not certify physical drive separation.';
  static const externalWarning =
      'External backup needs attention. Ask an Admin to check the destination.';
  static const externalLast = 'Last destination restore test (UTC)';
  static const externalNever = 'Not yet verified';
  static String externalPhase(String phase) => switch (phase) {
    'unconfigured' || 'disabled' => 'Daily destination copy is off.',
    'verified' => externalVerified,
    'paused' =>
      'Destination copy paused: Admin review is required after restore or access changes.',
    'clock' => 'Destination copy paused: the clock moved backwards.',
    'error' => 'Destination backup state could not be read.',
    'unavailable' =>
      'Destination is missing, changed or its verified copy no longer validates.',
    'failed' => externalFailed,
    'running' => 'Interrupted destination copy will resume.',
    _ => 'Destination copy is due.',
  };
  static const schedule = 'Automatic local backups';
  static const scheduleHelp =
      'Run while Munshi is open, including while locked. After downtime, one catch-up backup runs. No snapshots are automatically deleted.';
  static const scheduleInterval = 'Interval';
  static const scheduleEnable = 'Enable automatic local backups';
  static const scheduleSave = 'Save backup schedule';
  static const scheduleSaved = 'Backup schedule saved.';
  static const scheduleOff = 'Automatic local backups are off';
  static const scheduleDue = 'Next automatic local backup (UTC)';
  static const scheduleLast = 'Last automatic restore test (UTC)';
  static const scheduleWarning =
      'Automatic backup needs attention. Open Local backups as an Admin.';
  static String schedulePhase(String phase) => switch (phase) {
    'unconfigured' || 'disabled' => scheduleOff,
    'paused' =>
      'Automatic backups paused: an active Admin must review the schedule after restore or access changes.',
    'clock' => 'Automatic backups paused: the system clock moved backwards.',
    'error' =>
      'Automatic backup state could not be read. Existing records were retained.',
    'failed' => 'Last automatic backup failed. Retry is due after one minute.',
    'running' => 'Automatic backup interrupted; the saved request will resume.',
    'verified' => 'Last automatic backup restored and verified in isolation.',
    _ => 'Automatic local backup is due.',
  };
  static const backups = 'Local backups';
  static const backupIntro =
      'Create a consistent snapshot and test restoring it in an isolated temporary database.';
  static const backupLocalOnly =
      'Local copies are on this PC. A separate-drive copy is not configured.';
  static const backupCreate = 'Create and test local backup';
  static const backupNew = 'Start a new backup';
  static const backupRefresh = 'Recheck backup files';
  static const backupNever = 'No verified local backup';
  static const backupVerified = 'Last verified local backup (UTC)';
  static const backupAttempt = 'Last attempt (UTC)';
  static const backupIncomplete =
      'Latest attempt is incomplete, failed or no longer validates. A previous verified copy may still be available.';
  static const backupLocation = 'Saved location';
  static const backupSaved =
      'Local snapshot restored and verified in isolation. The active shop database was not replaced.';
  static const backupFailed =
      'Backup could not be confirmed. Recheck the files or retry. No live restore was performed.';
  static const users = 'Manage users';
  static const userName = 'User name';
  static const backUsers = 'Back to users';
  static const usersIntro =
      'Admin controls access. Financial limits are reviewed separately.';
  static const usersFailed =
      'User change could not be confirmed. Refresh and review access before retrying.';
  static const userSaved = 'User access saved.';
  static const addUser = 'Create user';
  static const userRole = 'Role';
  static const active = 'Active';
  static const inactive = 'Inactive';
  static const editAccess = 'Change access';
  static const accessReason = 'Reason for access change';
  static const accessEffect =
      'Changing role or active status signs this user out and invalidates outstanding approvals. The last active Admin is protected.';
  static const saveAccess = 'Confirm access change';
  static const refreshUsers = 'Refresh users';
  static const app = 'Munshi';
  static const setup = 'Create your Admin account';
  static const setupIntro = 'Start with the person who manages this shop.';
  static const pilot = 'Kiryana · English · PKR';
  static const name = 'Your name';
  static const username = 'Username';
  static const usernameHelp =
      'Start with a letter. Use letters, numbers, dots, hyphens or underscores.';
  static const pin = 'PIN';
  static const pinHelp = 'Use 6–12 digits. Keep your PIN private.';
  static const confirmPin = 'Confirm PIN';
  static const create = 'Create Admin account';
  static const unlock = 'Unlock';
  static const unlockIntro = 'Sign in to your shop workspace.';
  static const recoverLink = 'Use an offline recovery code';
  static const recovery = 'Recover Admin access';
  static const recoveryIntro =
      'Use the offline code saved for this Admin account. Resetting the PIN signs everyone out and cancels pending approvals.';
  static const recoveryCaution =
      'Codes issued before a database restore or repair no longer work.';
  static const recoveryCode = 'Offline recovery code';
  static const newPin = 'New PIN';
  static const reset = 'Reset PIN';
  static const back = 'Back to unlock';
  static const saveCode = 'Keep this recovery code offline';
  static const codeIntro =
      'Write down this code and keep it in a safe place away from this PC. It can reset your Admin PIN once.';
  static const codeWarning =
      'This code is shown once. A new code replaces the previous unused code. After restore or repair, sign in and issue a fresh code.';
  static const savedCode = 'I have saved this code somewhere safe';
  static const continueLabel = 'Continue';
  static const workspace = 'Workspace';
  static const shopSetup = 'Set up your shop';
  static const shopSetupIntro =
      'Save the identity of this shop and its one register.';
  static const shopName = 'Shop name';
  static const phone = 'Shop phone (optional)';
  static const registerName = 'Register name';
  static const mainRegister = 'Main register';
  static const cashDrawer = 'Cash drawer';
  static const chooseDrawer = 'Select the existing drawer';
  static const newDrawerNote =
      'A Cash drawer account will be created. Enter its opening balance in a separate reviewed step.';
  static const shopDefaults = 'Kiryana · English · PKR · Asia/Karachi';
  static const saveShop = 'Save shop details';
  static const shopSetupFailed =
      'Could not save shop details. Check the fields and retry. If already saved, lock and unlock to load them.';
  static const adminSetupNeeded = 'Ask an Admin to complete the shop setup.';
  static const openingNext =
      'Account opening balances still need a separate review before recording money movements.';
  static const accounts = 'Money accounts';
  static const openingPolicy = 'Reviewed opening limit (Rs)';
  static const openingPolicyHelp =
      'Choose the maximum original account opening an Admin may approve. No limit is pre-granted.';
  static const reviewLimit = 'Save reviewed limit';
  static const changeLimit = 'Change limit';
  static const addAccount = 'Add bank or wallet account';
  static const reviewOpening = 'Review opening';
  static const needsOpening = 'Not entered';
  static const account = 'Account';
  static const type = 'Type';
  static const openingBalance = 'Opening (Rs)';
  static const cutover = 'Cutover';
  static const accountSetupAdmin = 'Account setup is managed by an Admin.';
  static const expected = 'Expected balance (Rs)';
  static const receiving = 'Receiving';
  static const on = 'On';
  static const off = 'Off';
  static const bank = 'Bank';
  static const wallet = 'Wallet';
  static const cash = 'Cash';
  static const accountName = 'Account name';
  static const provider = 'Bank or wallet provider';
  static const openingAmount = 'Opening amount (Rs)';
  static const openingDate = 'Cutover date (YYYY-MM-DD)';
  static const openingNote = 'Opening note / evidence';
  static const acceptPayments = 'Accept customer payments';
  static const recordedBalanceNote =
      'Expected balances reflect recorded openings and movements. They are not verified bank balances.';
  static const dedicatedAccountNote =
      'Use a dedicated shop account where possible, or record personal additions and withdrawals.';
  static const openingReviewTitle = 'Confirm original account opening';
  static const openingReviewHelp =
      'This records one cutover balance, not a new receipt or sale. Check the account, amount, date and note before entering your PIN.';
  static const saveOpening = 'Approve and save opening';
  static const pendingOpening =
      'A pending opening needs review. Resolve it before starting another.';
  static const pendingOtherAdmin =
      'Unlock as the Admin who started the pending opening to resolve it.';
  static const resumeOpening = 'Review pending opening';
  static const discardPending = 'Discard unposted opening';
  static const discardReason = 'Reason for discarding';
  static const openingSaved = 'Original account opening saved.';
  static const openingCancelled =
      'Unposted opening discarded. Its audit history is retained.';
  static const openingPolicySaved = 'Opening limit saved for review.';
  static const openingFailed =
      'Could not confirm the opening result. Check the details or PIN and retry the same pending request. Refresh before starting another.';
  static const backWorkspace = 'Back to workspace';
  static const backAccounts = 'Back to accounts';
  static const refresh = 'Refresh';
  static const cancel = 'Cancel';
  static const invalidMoney =
      'Enter a nonnegative amount with up to two decimal places.';
  static const invalidDate = 'Enter a valid date as YYYY-MM-DD.';
  static String accountType(String value) => switch (value) {
    'cash' => cash,
    'wallet' => wallet,
    _ => bank,
  };
  static const signedIn = 'Signed in';
  static const adminRole = 'Admin';
  static const managerRole = 'Manager';
  static const cashierRole = 'Cashier';
  static const lock = 'Lock';
  static const security = 'Account security';
  static const rotateIntro =
      'Issue a new offline recovery code for your Admin account. Enter your current PIN to continue.';
  static const rotate = 'Issue new recovery code';
  static const lockedHelp =
      'Locks after five minutes without input or when this window loses focus.';
  static const local = 'Saved on this PC';
  static const storageUnavailable = 'Data unavailable';
  static const backupUnconfigured = 'Separate-drive backup not configured';
  static const opening = 'Opening your workspace…';
  static const unavailable = 'Your data could not be opened';
  static const unavailableHelp =
      'Close any other Munshi window and retry. If this continues, keep the data folder intact for verified recovery.';
  static const retry = 'Retry';
  static const theme = 'Switch light or dark theme';
  static const required = 'Enter a value.';
  static const invalidContact = 'Use up to 80 characters.';
  static const invalidShopName = 'Enter a shop name, up to 160 characters.';
  static const invalidRegisterName =
      'Enter a register name, up to 80 characters.';
  static const invalidUser = 'Use a valid username, up to 80 characters.';
  static const invalidPin = 'Enter 6–12 digits.';
  static const mismatch = 'PINs do not match.';
  static const working = 'Please wait…';
  static const setupSaved =
      'Admin account saved. Unlock with your PIN. You can issue a fresh recovery code after signing in.';
  static const resetSaved = 'PIN reset. Unlock with your new PIN.';
  static const locked = 'Workspace locked. Enter your PIN to continue.';
  static const setupFailed =
      'Could not create the account. Check the details and retry. If it was already saved, reopen Munshi and unlock.';
  static const loginFailed =
      'Could not unlock. Check your username and PIN. After five failed attempts, wait one minute before trying again.';
  static const recoveryFailed =
      'Recovery was not accepted. Check the Admin username and unused code. If a previous attempt saved the reset, unlock with the new PIN.';
  static const rotationFailed =
      'Could not issue a code. Check your current PIN and session. Unlock again if needed.';
  static String message(String key) => switch (key) {
    'restoreFailed' => restoreFailed,
    'restoreSaved' => restoreSaved,
    'restoreCheck' => restoreCheck,
    'cleanupFailed' => cleanupFailed,
    'retentionFailed' => retentionFailed,
    'externalSaved' => externalSaved,
    'externalVerified' => externalVerified,
    'externalFailed' => externalFailed,
    'scheduleSaved' => scheduleSaved,
    'backupSaved' => backupSaved,
    'backupFailed' => backupFailed,
    'usersFailed' => usersFailed,
    'userSaved' => userSaved,
    'setupSaved' => setupSaved,
    'pinReset' => resetSaved,
    'locked' => locked,
    'setupFailed' => setupFailed,
    'loginFailed' => loginFailed,
    'recoveryFailed' => recoveryFailed,
    'rotationFailed' => rotationFailed,
    'shopSetupFailed' => shopSetupFailed,
    'adminSetupNeeded' => adminSetupNeeded,
    'openingFailed' => openingFailed,
    'openingSaved' => openingSaved,
    'openingCancelled' => openingCancelled,
    'openingPolicySaved' => openingPolicySaved,
    _ => unavailableHelp,
  };
  static const collapseNavigation = 'Collapse navigation';
  static const expandNavigation = 'Expand navigation';
  static const workspaceIntro =
      'Select a workspace module from the left navigation sidebar.';
  static const receivingTitle = 'Receiving';
  static const receivingHelp =
      'Accept goods against saved purchase sources. Inventory and supplier payable post atomically; third-party freight stays separate.';
  static const receivingEmpty =
      'No open purchase sources with remaining quantity.';
  static const receivingRemaining = 'Remaining';
  static const receiveAction = 'Receive';
  static const receivingQuantity = 'Accepted quantity';
  static const receivingUnit = 'Unit';
  static const receivingDate = 'Receipt date (YYYY-MM-DD)';
  static const receivingNote = 'Note (optional)';
  static const receivingFreightHeading =
      'Optional third-party freight / delivery (E-03)';
  static const receivingFreightHelp =
      'Recorded separately as a Shop transport paid expense. Never added to stock cost or supplier payable.';
  static const receivingFreightAmount = 'Freight amount (Rs, optional)';
  static const receivingFreightAccount = 'Paid from account';
  static const receivingFreightDesc = 'Freight description (optional)';
  static const receivingReviewAction = 'Review receipt';
  static const receivingReviewTitle = 'Review accepted receipt';
  static const receivingAccepting = 'Accepting quantity';
  static const receivingRemainingAfter = 'Remaining after receipt';
  static const receivingGoodsCost = 'Accepted goods cost';
  static const receivingPayableChange = 'Supplier balance';
  static const receivingPayableAfter = 'Supplier balance after';
  static const receivingFreightSeparate = 'Separate freight expense';
  static const receivingFreightCategory = 'Shop transport';
  static const receivingConfirmAction = 'Approve and post receipt';
  static const receivingDoc = 'Posted receipt';
  static const receivingFreightRecorded = 'Separate freight expense';
  static const receivingSaved = 'Accepted receipt posted.';
  static const receivingInvalid =
      'Enter a valid quantity within the remaining source quantity, date, and optional freight details.';
  static const receivingLoadFailed =
      'Open purchase sources could not be loaded.';
  static const receivingFailed =
      'Receipt could not be posted. Check remaining quantity, open shift for cash freight, and retry.';
  static const supplierPaymentsTitle = 'Supplier payments';
  static const supplierPaymentsHelp =
      'Pay recorded supplier balances or advances from an explicit money account.';
  static const supplierPaymentsEmpty = 'No suppliers recorded yet.';
  static const supplierPayAction = 'Pay';
  static const supplierPaymentAccount = 'Pay from account';
  static const supplierPaymentAmount = 'Payment amount (Rs)';
  static const supplierPaymentDate = 'Payment date (YYYY-MM-DD)';
  static const supplierPaymentReason = 'Payment note / reference';
  static const supplierPaymentReviewAction = 'Review payment';
  static const supplierPaymentReviewTitle = 'Review supplier payment';
  static const supplierPaymentConfirmAction = 'Approve and post payment';
  static const supplierPaymentDoc = 'Posted payment';
  static const supplierPaymentAccountAfter = 'Account balance';
  static const supplierPaymentSaved = 'Supplier payment posted.';
  static const supplierPaymentInvalid =
      'Enter a valid positive amount within account balance, YYYY-MM-DD date, and reason.';
  static const supplierPaymentLoadFailed =
      'Supplier balances and accounts could not be loaded.';
  static const supplierPaymentFailed =
      'Supplier payment could not be posted. Check account funds, open shift for cash drawer, and retry.';
  static const salesTitle = 'Sales / POS';
  static const salesHelp =
      'Scan barcodes or search products, review cart items, and complete cash, electronic, partial, or udhaar sales.';
  static const salesBarcodeScan = 'Scan barcode (Enter to add)';
  static const salesBarcodeAdd = 'Scan';
  static const salesSearch = 'Search products';
  static const salesFind = 'Find';
  static const salesNoProducts = 'No matching products found.';
  static const salesPriceNotSet = 'No saved price';
  static const salesSelectProduct = 'Select';
  static const salesAddToCart = 'Add to cart';
  static const salesQty = 'Quantity';
  static const salesRate = 'Unit rate (Rs)';
  static const salesExpiry = 'Expiry (YYYY-MM, optional)';
  static const salesCartHeading = 'Cart';
  static const salesTotal = 'Total';
  static const salesCartEmpty = 'Cart is empty. Scan a barcode or select a product.';
  static const salesExpiredBadge = 'EXPIRED';
  static const salesExpiringSoonBadge = 'EXPIRING SOON';
  static const salesRemoveLine = 'Remove line';
  static const salesExpiryOwnerNotice =
      'Owner Mode (E-04): Expiring or expired items are flagged above. Checkout remains non-blocking and records an automatic audit note.';
  static const salesCheckoutHeading = 'Checkout';
  static const salesCustomer = 'Customer';
  static const salesAccount = 'Payment account';
  static const salesPaidNow = 'Paid now (Rs, blank or 0 for udhaar)';
  static const salesTender = 'Cash tendered (Rs, optional)';
  static const salesDate = 'Sale date (YYYY-MM-DD)';
  static const salesElectronicConfirm =
      'I confirmed the electronic payment arrived in this account';
  static const salesCompleteAction = 'Complete sale';
  static const salesRecentHeading = 'Recent sales';
  static const salesPostedDoc = 'Posted sale';
  static const salesExpiryAuditRecorded =
      'Automatic E-04 Owner Mode expiry audit note recorded.';
  static const salesLoadFailed = 'Sales catalog and accounts could not be loaded.';
  static const salesBarcodeNotFound = 'No product matched that barcode.';
  static const salesPriceRequired =
      'Scanned product has no saved price. Select it manually and enter a rate.';
  static const salesLineInvalid =
      'Enter a valid quantity, positive unit rate, and optional YYYY-MM expiry.';
  static const salesInvalidCheckout =
      'Select a customer, valid YYYY-MM-DD date, paid amount up to cart total, and valid tender or electronic confirmation.';
  static const salesSaved = 'Sale posted.';
  static const salesFailed =
      'Sale could not be posted. Check stock, cost floor, open cash shift, and retry.';
  static const returnsTitle = 'Returns & exchanges';
  static const returnsHelp =
      'Post sale returns into saleable or quarantine stock, run equal-price exchanges, and settle open customer refund obligations.';
  static const returnsTabReturn = 'Item return';
  static const returnsTabExchange = 'Equal exchange';
  static const returnsTabRefunds = 'Settle refunds';
  static const returnsNoLines = 'No posted sale lines have remaining returnable quantity.';
  static const returnsNoReplacements =
      'No other in-stock products are available for an equal exchange.';
  static const returnsNoRefunds = 'No open customer refund obligations.';
  static const returnsNoRefundAccounts =
      'Add a bank or wallet account with recorded funds before settling refunds.';
  static const returnsSaleLine = 'Original sale line';
  static const returnsQty = 'Return quantity';
  static const returnsBucket = 'Return bucket';
  static const returnsBucketSaleable = 'Saleable stock';
  static const returnsBucketQuarantine = 'Quarantine stock';
  static const returnsDate = 'Effective date (YYYY-MM-DD)';
  static const returnsReason = 'Reason';
  static const returnsPostAction = 'Post item return';
  static const returnsReplacementProduct = 'Replacement product (different item)';
  static const returnsReplacementQty = 'Replacement quantity';
  static const returnsReplacementRate = 'Replacement rate (Rs)';
  static const returnsPostExchangeAction = 'Post equal exchange';
  static const returnsObligation = 'Open refund obligation';
  static const returnsRefundAccount = 'Pay refund from bank / wallet';
  static const returnsRefundAmount = 'Refund amount (Rs)';
  static const returnsRefundConfirm =
      'I confirmed the refund payout was sent from this account';
  static const returnsPostRefundAction = 'Post refund payout';
  static const returnsPostedDoc = 'Posted return';
  static const returnsExchangeDoc = 'Posted equal exchange';
  static const returnsRefundDoc = 'Posted refund payout';
  static const returnsLoadFailed = 'Returnable sales and refunds could not be loaded.';
  static const returnsInvalid =
      'Enter a valid quantity within remaining sold quantity, YYYY-MM-DD date, and reason.';
  static const returnsSaved = 'Item return posted.';
  static const returnsFailed =
      'Return could not be posted. Check remaining quantity and retry.';
  static const returnsExchangeMismatch =
      'Replacement total must exactly match the returned line credit (net Rs 0).';
  static const returnsExchangeInvalid =
      'Select a different in-stock product, valid quantities/rate, YYYY-MM-DD date, and reason.';
  static const returnsExchangeSaved = 'Equal exchange posted.';
  static const returnsExchangeFailed =
      'Equal exchange could not be posted. Check replacement stock, cost floor, and equal net price.';
  static const returnsRefundInvalid =
      'Enter a positive amount up to the remaining obligation, YYYY-MM-DD date, and confirm payout.';
  static const returnsRefundSaved = 'Customer refund posted.';
  static const returnsRefundFailed =
      'Refund could not be posted. Check bank/wallet balance and remaining obligation.';
  static const customersTitle = 'Customers & udhaar';
  static const customersHelp =
      'Review customer udhaar balances and immutable ledgers, record cash or electronic collections, and post separate noncash waivers.';
  static const customersSearch = 'Search customers';
  static const customersEmpty = 'No customers recorded yet.';
  static const customersOpenLedger = 'Open ledger';
  static const customersCollectHeading = 'Collect udhaar payment';
  static const customersAccount = 'Receive into account';
  static const customersTender = 'Amount tendered (Rs)';
  static const customersChange = 'Actual change returned (Rs, optional)';
  static const customersDate = 'Effective date (YYYY-MM-DD)';
  static const customersReference = 'Reference / note (optional)';
  static const customersCollectAction = 'Post collection';
  static const customersWaiverHeading = 'Waive customer dues (noncash)';
  static const customersWaiverHelp =
      'Records a distinct noncash write-off of current running dues — never a cash receipt.';
  static const customersWaiverAmount = 'Waiver amount (Rs)';
  static const customersWaiverReason = 'Reason for waiver';
  static const customersWaiverAction = 'Post noncash waiver';
  static const customersLedgerHeading = 'Udhaar ledger history';
  static const customersLedgerEmpty = 'No ledger entries recorded for this customer yet.';
  static const customersCollectionDoc = 'Posted collection';
  static const customersWaiverDoc = 'Posted noncash waiver';
  static const customersLoadFailed = 'Customers and ledger could not be loaded.';
  static const customersCollectionInvalid =
      'Enter a positive tender, valid change below tender, YYYY-MM-DD date, and electronic confirmation when required.';
  static const customersCollectionSaved = 'Customer collection posted.';
  static const customersCollectionFailed =
      'Collection could not be posted. Check open cash shift or electronic confirmation and retry.';
  static const customersWaiverInvalid =
      'Enter a positive waiver amount within current dues, YYYY-MM-DD date, and reason.';
  static const customersWaiverSaved = 'Noncash waiver posted.';
  static const customersWaiverFailed =
      'Waiver could not be posted. Check current dues and retry.';
  static const shiftsTitle = 'Shifts & expenses';
  static const shiftsHelp =
      'Open and close cash shifts, record paid expenses (including separate E-03 freight), post owner withdrawals, and transfer between money accounts.';
  static const shiftsTabShift = 'Shift & close';
  static const shiftsTabExpenses = 'Expenses & freight';
  static const shiftsTabMovements = 'Withdrawals & transfers';
  static const shiftsTabAccounts = 'Accounts & history';
  static const shiftsOpenHeading = 'Open cash shift';
  static const shiftsCashAccount = 'Cash drawer account';
  static const shiftsOpeningCount = 'Opening cash count (Rs)';
  static const shiftsDate = 'Effective date (YYYY-MM-DD)';
  static const shiftsOpenAction = 'Open shift';
  static const shiftsActiveHeading = 'Active open shift';
  static const shiftsExpectedCash = 'Expected drawer cash';
  static const shiftsCloseHeading = 'Close cash shift';
  static const shiftsCountedCash = 'Actual counted cash (Rs)';
  static const shiftsCloseReason = 'Close reason / variance note';
  static const shiftsCloseAction = 'Close shift';
  static const shiftsExpensesHeading = 'Record paid expense';
  static const shiftsFreightNote =
      'E-03 policy: record third-party freight and delivery charges separately here as paid expenses (category Shop transport). Do not allocate freight into per-item landed cost.';
  static const shiftsFreightPreset = 'Separate freight / delivery expense (E-03)';
  static const shiftsExpenseAccount = 'Pay from account';
  static const shiftsExpenseCategory = 'Expense category';
  static const shiftsExpenseAmount = 'Amount (Rs)';
  static const shiftsExpenseDescription = 'Description / reference';
  static const shiftsExpenseAction = 'Post paid expense';
  static const shiftsRecentExpenses = 'Recent paid expenses';
  static const shiftsExpensesEmpty = 'No paid expenses recorded yet.';
  static const shiftsWithdrawalHeading = 'Owner withdrawal';
  static const shiftsWithdrawalReason = 'Withdrawal reason';
  static const shiftsWithdrawalAction = 'Post withdrawal';
  static const shiftsTransferHeading = 'Account transfer';
  static const shiftsTransferSource = 'From account';
  static const shiftsTransferDest = 'To account';
  static const shiftsTransferFee = 'Transfer fee (Rs, optional)';
  static const shiftsTransferRef = 'Transfer reference';
  static const shiftsTransferConfirm = 'Confirm completed transfer';
  static const shiftsTransferAction = 'Post transfer';
  static const shiftsAccountsHeading = 'Money account balances';
  static const shiftsHistoryHeading = 'Closed shift history';
  static const shiftsHistoryEmpty = 'No closed shifts recorded yet.';
  static const shiftsMovementsHeading = 'Recent money movements';
  static const shiftsMovementsEmpty = 'No money movements recorded yet.';
  static const shiftsReconciliationOk = 'Reconciliation OK (0 mismatches)';
  static const shiftsReconciliationAlert = 'Reconciliation mismatch detected';
  static const reportsTitle = 'Daily reports';
  static const reportsHelp =
      'Read-only daily activity summary, recorded earnings, balances, reconciliation checks, and immutable audit log.';
  static const reportsDate = 'Report date (YYYY-MM-DD)';
  static const reportsLoadAction = 'Load';
  static const reportsTabSummary = 'Daily & earnings';
  static const reportsTabBalances = 'Balances & stock';
  static const reportsTabReconciliation = 'Reconciliation';
  static const reportsTabAudit = 'Audit log';
  static const reportsDailyHeading = 'Daily activity';
  static const reportsEarningsHeading = 'Recorded earnings statement';
  static const reportsAccountsHeading = 'Expected money accounts';
  static const reportsPartiesHeading = 'Customer & supplier balances';
  static const reportsStockHeading = 'Stock valuation & open deficits';
  static const reportsReconciliationHeading = 'SQLite reconciliation views';
  static const reportsAuditHeading = 'Recent audit events';
  static const reportsAllViewsOk = 'All reconciliation views clean (0 mismatches)';
  static const reportsMismatchAlert = 'Reconciliation mismatch detected';
  static const backupRestoreTitle = 'Backup & restore';
  static const backupRestoreHelp =
      'Create consistent hot SQLite snapshots with SHA-256 manifests, verify database integrity, and restore safely with automatic pre-restore rollback snapshots.';
  static const backupLastHeading = 'Last backup status';
  static const backupNoneYet = 'No backup created yet in the default folder.';
  static const backupDestinationLabel = 'Destination folder path';
  static const backupCreateAction = 'Create backup now';
  static const backupIntegrityHeading = 'Integrity verification';
  static const backupVerifyLiveAction = 'Verify database integrity';
  static const backupRestoreHeading = 'Restore from backup';
  static const backupRestorePathLabel = 'Backup file path (.db)';
  static const backupVerifyFileAction = 'Inspect backup file';
  static const backupRestoreAction = 'Restore from backup';
  static const backupRestoreConfirmTitle = 'Confirm database restore';
  static const backupRestoreConfirmBody =
      'Restoring will replace the live shop database with the selected backup file. A timestamped pre-restore safety snapshot of the current database will be saved automatically before swapping, and any failure will roll back.';
  static const backupRestoreConfirmProceed = 'Confirm restore';
  static const backupRestoreCancel = 'Cancel';
  static const backupSafetyChecklistHeading = 'Restore safety checklist';
  static const backupSafetyCheckIntegrity =
      'Verifies PRAGMA integrity_check and PRAGMA foreign_key_check on the backup file';
  static const backupSafetyCheckSchema =
      'Rejects backups from a newer schema version than this app supports';
  static const backupSafetyCheckSha256 =
      'Validates sidecar .sha256.json checksum when present (warns if missing)';
  static const backupSafetyCheckSnapshot =
      'Saves a timestamped pre-restore safety snapshot before closing and swapping';
  static const backupSafetyCheckRollback =
      'Reopens, checks reconciliation views (0 mismatches), and rolls back on failure';
  static const backupAuditHeading = 'Recent backup & restore audit log';
  static const backupAuditEmpty = 'No backup or restore events recorded yet.';
  static const printReceiptAction = 'Print / Export receipt';
  static const printStatementAction = 'Print / Export statement';
  static const printPreviewTitle = 'Receipt preview & export';
  static const printStatementTitle = 'Udhaar statement preview & export';
  static const printClose = 'Close';
  static const printExportPdf = 'Export PDF';
  static const printExportEscPos = 'Export ESC/POS';
  static const printPaper58 = '58mm';
  static const printPaper80 = '80mm';
  static const stockAdjustmentsTitle = 'Stock count & claims';
  static const stockAdjustmentsHelp =
      'Reconcile physical stock-count shortages and record supplier return/claim write-offs using immutable weighted-average stock loss entries.';
  static const stockAdjTabCount = 'Physical stock count';
  static const stockAdjTabClaim = 'Supplier claims';
  static const stockAdjNoProducts = 'No products found in catalogue.';
  static const stockAdjNoSuppliers = 'No suppliers found.';
  static const stockAdjProduct = 'Product';
  static const stockAdjSupplier = 'Supplier';
  static const stockAdjReason = 'Claim reason';
  static const stockAdjCountedQty = 'Counted quantity (base unit)';
  static const stockAdjNote = 'Count note (optional)';
  static const stockAdjPostCount = 'Post shortage write-off';
  static const stockAdjClaimQty = 'Claim quantity (base unit)';
  static const stockAdjClaimRef = 'Supplier claim reference';
  static const stockAdjPostClaim = 'Post supplier claim';
  static const stockAdjHistoryHeading = 'Recent stock write-offs & claims';
  static const stockAdjHistoryEmpty = 'No stock write-offs recorded yet.';
  static const dashboardTitle = 'Shop dashboard';
  static const dashboardHelp =
      'Live read-only snapshot of today’s sales, cash drawer & shift status, open udhaar, stock alerts, and backup health.';
  static const dashboardRefresh = 'Refresh';
  static const dashboardTodaySales = 'Today’s sales';
  static const dashboardDrawerStatus = 'Cash & bank balance';
  static const dashboardOpenUdhaar = 'Open udhaar dues';
  static const dashboardLowStock = 'Low stock items';
  static const dashboardLastBackup = 'Last backup';
  static String role(String value) => switch (value) {
    'admin' => adminRole,
    'manager' => managerRole,
    _ => cashierRole,
  };
}
