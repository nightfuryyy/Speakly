# Đối chiếu ca tự động với 78 mục iOS

Đây là bản đồ kiểm thử, **không phải 78 mục đã đạt**. Xem [điều kiện đầy đủ](parity-acceptance.md) theo cùng ID. Một ca chỉ kiểm phần mô tả, không chứng minh các hành vi khác trong cùng mục.

- **U:** tên hàm Swift chạy bằng Swift Package Manager. **S:** tên hàm XCUITest hoặc Swift Testing chạy trên Simulator. Dấu gạch ngang nghĩa là chưa có ca trực tiếp trong nhóm đó. Tìm bằng chính tên hàm trong thư mục kiểm thử.
- **PARTIAL:** có kiểm tự động một phần. **CONTRACT:** mới có hợp đồng hoặc mô phỏng. **STATIC:** chỉ có kiểm tra cấu trúc hoặc gói. **NOT_BUILT:** chức năng chính chưa tích hợp. **DEVICE / SERVICE:** cần máy thật hoặc dịch vụ có quyền. Ngay cả mục chưa tích hợp có thể có kiểm tra hành vi khi thiếu điều kiện.
- **Mã:** tên tệp không có đuôi trong App hoặc các nguồn SpeaklyKit, bao gồm cả dịch vụ, thành phần mô phỏng và bộ đệm C. Tên một tệp có mặt trong danh sách không chứng minh mọi nhánh mã đã chạy.
- Chạy kiểm tra cấu trúc: `python3 ios/scripts/check-functional-coverage.py`. Lượt đầy đủ phải có đúng các tên U/S đã chạy thành công trên cùng bản dựng. Trong GitHub Actions, xem tóm tắt của đúng SHA ghép thử; kiểm gói thiết bị là bước riêng nếu được yêu cầu. Kết quả lọc tạm thời, dữ liệu mẫu, nhà cung cấp giả và bộ phát thử không thay cho dịch vụ thật (E), iPhone (D), VoiceOver hay bản ký.
- **Khi viết ca Swift:** tính riêng các biểu thức số học dài vào hằng có kiểu rõ ràng trước khi so sánh trong lệnh `#require` hoặc `#expect`. Ví dụ, dùng `let expectedBytes: Int = 44 + 90 * 48_000 * MemoryLayout<Int16>.size` rồi `try #require(wave.count == expectedBytes)`. Giữ nguyên điều kiện và biên kiểm tra. Tách lời gọi có thể ném lỗi ra trước macro; chỉ một lượt xanh trên Linux chưa đủ để kết luận mã dùng framework Apple biên dịch được.

### G01 · Chuỗi dựng và kiểm gói

- STATIC: CI của PR kiểm build và Simulator; lượt Release riêng trên iOS 27.0 mở lại app trực tiếp không dùng fixture. Kiểm gói A/B chưa ký, phiên bản, tài nguyên và quyền cần lượt riêng có phép trên đúng SHA. Mở trên Simulator không thay cho iPhone đã ký.
- Mã: `InstallProbe`, `StudyNavigation`
- U: —
- S: `testProductionAppColdLaunchAndRelaunchShowBundledToday`

### G02 · Cài đè và gia hạn bằng SideStore

- DEVICE: Cần cài A → B, duy trì dữ liệu, ký lại, gia hạn và thử khi ngoại tuyến trên iPhone.
- Mã: `InstallProbe`
- U: —
- S: —

### G03 · Phân phối bằng TestFlight

- SERVICE: Chưa phát hành. Cần ký hợp lệ, tài khoản được cấp quyền và thử khôi phục sau cài đặt.
- Mã: —
- U: —
- S: —

### N01 · Bài đầu tiên ngoại tuyến

- PARTIAL: Mở mới và mở lại vào bài cài sẵn không dùng fixture; ca riêng kiểm nghe mẫu, thu giả, nghe lại, sang câu mới và phục hồi. Không đại diện cho chế độ máy bay hoặc âm thanh thật.
- Mã: `SpeaklyApp`, `StudyNavigation`, `PracticeModel`, `PracticeScreen`, `LocalStore`, `TestAudio`, `LocalTakeFilesControls`, `LocalTakeImport`
- U: `movesByIDAndRecoversWithoutMigratingUnknownIDs`, `savedCursorSurvivesNewRepository`, `previousTakeSurvivesInterruptionAndQuietRetry`, `leavingTheScreenKeepsTheTakeAndPressingStopIsNotAnError`, `fileTakeUsesLocalPathKeepsLastGoodOnFailureAndCountsOnlyOnce`, `exportedPCMFilesKeepExactSamplesAndRejectPartialQuietOrOverlongInput`
- S: `pickerAudioValidatesBeforeReplacingAndNeverEntersApprovedReview`, `pickerDecodesStereoTailWithoutReadingBeyondEnd`, `testOfflineLoopAndResume`, `testCaptureBundledRootsAndAssistant`, `testProductionAppColdLaunchAndRelaunchShowBundledToday`

### W01 · Điều hướng giữa các nhóm

- PARTIAL: Các lối vào đang có; còn phải đối chiếu toàn bộ 14 đường dẫn, trạng thái quay lại và ID cũ.
- Mã: `StudyNavigation`, `LearningLibrary`, `PhoneScore`, `LearningSession`, `SavedConversationShelf`, `MediaPracticeScreen`, `SpeaklyWeb`, `SpeaklyLibraryHome`, `PracticeLessonChrome`, `TodayTopics`
- U: `nativeLearningProjectionAndWebBookmarkIDs`, `learningCursorBookmarksAndTurnBounds`, `directEntryKeepsContextAndResumesTheActualRoutine`
- S: `testTopicMovesBetweenCardsAndBackWithoutAudio`, `testReadingAllowsFullPassageAndReturnsToSentence`, `testScriptedRoleplayAndEmptyDraftGuard`, `testRoutineRequiresListeningBeforeAdvancing`, `testBankOpensBilinguallyWithoutSendingAnAnswer`, `testQuickInterviewBackReturnsToLibraryWithoutOpeningSetup`, `testBookmarkReviewAndTransferEntry`, `testPronunciationAndMediaOpenInTheLibrary`, `testAllAdvancedModesOpenWithoutPermission`, `testCaptureBundledRootsAndAssistant`, `testFourTabsShareOneNavigationBarAndKeepTheirHeadings`, `testTodayChoosesBundledTopicAndRestoresSelectedLessonAndLine`

### W02 · Tiếng Việt, tiếng Anh và trợ năng

- PARTIAL: Kiểm nhãn Anh–Việt và sao lưu với chữ cỡ AX3; chưa chứng minh mọi bản dịch, chuyển ngôn ngữ giữa lượt hay cỡ chữ tối đa.
- Mã: `SpeaklyApp`, `PracticeScreen`, `NativeAssistantScreen`, `ReviewTransferScreen`
- U: `assistantSeparatesOfflineHelpAndDraftsFromLanguageRequests`, `assistantPreservesExplicitTopicQuantityAndCEFRWithoutChangingTheRequestedMode`
- S: `testW02C18AssistantEnglishIPADoesNotInventPageContext`, `testG04W02LargeTextEnglishBackupPreviewRemainsReachable`, `testG04W02LargeTextVietnameseBackupSurvivesRotation`, `testBankOpensBilinguallyWithoutSendingAnAnswer`, `testFourTabsShareOneNavigationBarAndKeepTheirHeadings`, `testAssistantKeyboardAndRotationKeepActionsAndSentenceReachable`, `testReturningLearnerStartsWithCompactStepsAndCanOpenThem`

### W03 · Đổi bài và phản hồi đến muộn

- PARTIAL: Kiểm phản hồi sau hủy, đổi câu và ghi đồng thời. Cần thêm gián đoạn phần cứng, mạng thật và tắt app ở những ranh giới khác. Có ca đóng nháp đọc và quay về đúng câu có sẵn trong cùng tiến trình.
- Mã: `PracticeModel`, `RecordingRequestState`, `PublicCurriculumScreen`
- U: `publicTopicsCannotShiftBundledBookmarksOrClipPositions`, `publicCancellationDoesNotPublishLateResults`, `recordingConsentRejectsCanceledOrOldTakeAfterAFailedRetake`, `recordingLateSuccessCannotAttachToANewSentenceEvenWithoutViewCancellation`, `practicesDuringOpeningAndBookmarkSaveUseFreshRevisions`, `aReadingOrInterviewTurnOnlyChangesStudyDays`, `bookmarkPressedDuringDelayedPracticeIsCommittedOnTheNewRevision`, `todayTopicSwitchSerializesPositionAndInvalidatesPreviousTake`
- S: `testC13C16SameTakeFeedbackSurvivesCompareAndReplayButNotSentenceChange`, `testReadingDraftCannotReplaceTheBundledLineOrPersistAfterClosing`, `testTodayTopicCancelBusyGuardAndExactBookmarkAndProgress`

### W04 · Hợp đồng gói nội dung

- PARTIAL: Đối chiếu mẫu đóng gói và trường hỏng song song với các kiểm tra Node. Không chứng minh quyền phân phối hay toàn bộ bản thu web.
- Mã: `Lesson`, `LearningCatalog`, `MediaLibrary`, `PronunciationCatalog`, `AdvancedSnapshot`, `AdvancedSnapshotContrasts`, `AdvancedSnapshotMoreContrasts`, `AdvancedSnapshotStories`, `AdvancedSnapshotGap`
- U: `exportedContractRoundTrip`, `nativeLearningProjectionAndWebBookmarkIDs`, `learningCatalogRejectsDuplicateIDsAndOversize`, `mediaExportDecodesAndCoversPublicExercises`, `frozenPronunciationLessonsDecode`, `malformedPronunciationDataDoesNotExposeInvalidSelection`, `v60PackAndShapeGuard`
- S: —

### C01 · Kho công khai

- PARTIAL: Lưu lựa chọn nguồn, tải thủ công, có 15 loại nội dung và kho đi kèm khi mất mạng. Kiểm định dạng từ bộ xuất Worker, hủy và giữ bộ đệm qua lỗi; chưa thử máy chủ thật hoặc tải âm thanh gốc.
- Mã: `PublicCurriculum`, `PublicCurriculumScreen`, `DevicePublicCurriculum`, `ServiceHosts`, `CurriculumAdapter`, `PublicPronunciation`, `SimulatorLessonFixtures`, `PublicMediaCurriculum`, `PublicSourceSelection`
- U: `publicPronunciationPreservesNativeSlotsAndFallsBack`, `publicWireEnvelopesAreTypedAndBoundedForAllKindNames`, `publicTransportOnlyFormsAnonymousGETsToTheFixedEndpoint`, `publicPagingSkipsDamagedRowsAndPreservesStableIDs`, `publicFailedRefreshNeverDiscardsTheLastGoodSnapshot`, `publicTopicsCannotShiftBundledBookmarksOrClipPositions`, `publicAdaptersDoNotCarryStaleChecksOrProviderMetadata`, `publicCancellationDoesNotPublishLateResults`, `publicRefreshSharesOneDeadlineAndLeavesUsableEarlierResults`, `publicLateTransportCannotPublishAfterCancelAndUnsupportedKindsNeverFetch`, `publicWorkerMediaRendersAllFourKindsAndKeepsBundledFallbackStable`, `publicMediaRejectsUnusableRowsAndNeverBuildsPlaybackURLs`, `publicSourcePersistsOnlyPreferenceAndRejectsLateOverwrites`, `publicSharedLearningKeepsExactBookmarksAndIncludesDownloadedReplies`
- S: `testPublicCatalogStartsOnBundledLessonsUntilUserFetches`, `testRefreshFailureKeepsLastGoodLessonsOpenable`, `testDownloadedPublicTopicAppearsInMainLibraryAndBundleSwitchClearsIt`

### W05 · Giữ ID và vị trí

- PARTIAL: Mở lại đúng câu, không đổi ID từ xa thành vị trí cục bộ. Cần quá trình nâng cấp trên thiết bị. Có ca đóng nháp đọc và quay về đúng câu có sẵn trong cùng tiến trình.
- Mã: `LocalStore`, `Lesson`, `PracticeModel`, `UnsavedWork`, `LearningServices`
- U: `movesByIDAndRecoversWithoutMigratingUnknownIDs`, `savedCursorSurvivesNewRepository`, `corruptAndUnrelatedPositionNeverChangeTheLesson`, `missingRemoteRowsAreKeptButNeverMatchedToLocalSlots`, `publicTopicsCannotShiftBundledBookmarksOrClipPositions`, `todayBundledTopicsKeepExactPublicIDsAndSafeAudio`
- S: `testOfflineLoopAndResume`, `testBookmarkOpensExactLineWithoutMovingLibrary`, `testReadingDraftCannotReplaceTheBundledLineOrPersistAfterClosing`, `testTodayChoosesBundledTopicAndRestoresSelectedLessonAndLine`, `testLearningRoutesKeepBothCursorsWhenReturningToAnotherTab`, `testTypedReplySurvivesATabSwitch`, `testSheetAsksBeforeDiscardingAnInterview`

### W06 · Sao lưu hai chiều

- PARTIAL: Nhóm được phép, hồ sơ tự chọn, lượt nhập hủy và xuất kiểm tra ngược. Không đồng nhất với sao lưu toàn bộ web hoặc iCloud.
- Mã: `ReviewTransferScreen`, `SimulatorReviewFiles`, `ReviewFileTransfer`, `WebStudyBackup`, `LearningBackup`
- U: `reviewWireRoundTrip`, `reviewReturnedFromWeb`, `rejectsInvalidOrOverbroadStudyImports`, `filesPreviewDoesNotChangeStateAndOnlyChosenGroupsRestore`, `recoveredReviewRejectsRoutineWritesAndAllowsConfirmedStudyRestore`, `staleReviewExportRejectsChangedAndDeletedProfileAtBothBoundaries`, `staleReviewExportRejectsRecoveryTransitionsAndChangedActiveGeneration`, `staleReviewExportRejectsChangedContentsUnderTheSameRevision`, `filesExportRequiresExplicitProfileConsentEvenAfterOptedInImport`, `filesFlashcardImportShowsCountsAndMergesWithoutOverwriting`, `elevenGroupTransferRestoresLiveLearningBeforeAndAfterRestart`, `samplePaceRoundTripsThroughWebBackupsWithoutTouchingBookmarks`, `dictationTransfersSanitizeUnsafeIDsAndPreserveUnrelatedGroups`, `nativeLearningMigratesOnlyUnrepresentedGroupsAndRejectsInvalidRestore`, `onlySharedLearningWritesInvalidateTheOpenReviewRevision`
- S: `testW06W07BackupPreviewCancelThenSelectiveRestoreAndExport`, `testW06W07InvalidFileAndProfileOptInAreIndependent`, `testW06W07EmptyRestoreSelectionBlocksReplacementAndCancelPreservesBookmark`, `testW06FlashcardsMergeNotReplaceAndReimportIsNoOp`

### W07 · Khôi phục an toàn

- PARTIAL: Tệp lỗi, trạng thái cũ, nhóm rỗng, gián đoạn ghi và khôi phục chọn lọc. Chưa mô phỏng hết đĩa iPhone hay giết tiến trình lúc ghi thực.
- Mã: `ReviewSnapshotStore`, `ReviewFileTransfer`, `LocalReviewWorkspace`
- U: `interruptedReviewSnapshotPublishesOnlyWholeGenerations`, `unreadableCurrentGenerationIsNotTreatedAsCorruption`, `reviewGenerationCleanupIgnoresLookalikeFoldersAndLinks`, `filesCancellationAndStaleConfirmationDoNotOverwriteNewerProgress`, `filesAreBoundedAndDirectoriesOrWrongFormatsLeaveStoreUntouched`, `ambiguousCardsNeverReplaceAReadableSnapshot`, `savedHistoryCannotDiscardPendingPracticeOrToggleImportedStars`
- S: `testW06W07BackupPreviewCancelThenSelectiveRestoreAndExport`, `testW06W07InvalidFileAndProfileOptInAreIndependent`, `testW06W07EmptyRestoreSelectionBlocksReplacementAndCancelPreservesBookmark`

### C02 · Đăng nhập sau khi ký

- NOT_BUILT: Chỉ xác nhận mặc định cục bộ. Chưa có tích hợp đăng nhập qua trình duyệt, AASA hoặc callback sau ký.
- Mã: `NativeProgressContract`
- U: `localOnlyOnEveryOS`
- S: —

### C03 · Phiên và PKCE

- NOT_BUILT: Chưa có phiên native để kiểm PKCE, mã một lần, hủy hoặc đăng xuất. Không lấy giao diện web làm bằng chứng.
- Mã: —
- U: —
- S: —

### C04 · Phân quyền theo dịch vụ

- CONTRACT: Chỉ kiểm hợp đồng khả năng được phép; chưa có phiên dịch vụ thật hay quyền kho riêng.
- Mã: `NativeProgressContract`
- U: `readCapabilitiesWithoutCreatingAnAccount`, `rejectsInvalidOrAmbiguousEnvelope`
- S: —

### C05 · Các nhóm đồng bộ

- CONTRACT: Kiểm đúng bảy nhóm, dữ liệu riêng và kích thước gói. Không chứng minh PUT hay đồng bộ giữa máy.
- Mã: `NativeProgressContract`
- U: `exactlySevenProgressGroups`, `privateAndMalformedGroupsRejectTheWholeSnapshot`, `compactDataLimitExcludesEnvelope`
- S: —

### C06 · Xung đột phiên bản

- CONTRACT: Không tự thử lại khi xung đột; chưa xử lý phiên thật, màn hình giải quyết xung đột hay hai máy.
- Mã: `NativeProgressContract`
- U: `conflictsAndRateLimitsAreNotAutomaticRetries`
- S: —

### W08 · Mở buổi học

- PARTIAL: Có vòng nghe–nói–nghe lại, lưu và vào trợ lý. Chưa đối chiếu trọn bố cục, lần đầu và lần sau như web.
- Mã: `StudyNavigation`, `PracticeScreen`
- U: —
- S: `testOfflineLoopAndResume`, `testBookmarkReviewAndTransferEntry`, `testPronunciationAndMediaOpenInTheLibrary`, `testW29C19NoKeyKeepsOfflineHelpAndDraftWithoutSending`

### W09 · Bài nói theo chủ đề

- PARTIAL: Chọn chủ đề và luyện ngay tại Hôm nay, giữ đúng câu sau khi mở lại; câu cuối đã hoàn thành mở lại đúng câu ở bước nghe. Kiểm tốc độ mẫu, chuyển thẻ và đánh dấu. Chưa xác minh hết tổ hợp lọc và tốc độ khi phát thật. Có kiểm tra tổ hợp mục tiêu, cấp độ và truy vấn có dấu với dữ liệu gói.
- Mã: `PracticeScreen`, `LearningControls`, `SamplePacePicker`, `LearningSession`, `TodayTopics`
- U: `paceChangesOnlyTheReferenceNotTheTake`, `learningCursorBookmarksAndTurnBounds`, `bookmarksAndGradesSurviveReopeningAcrossTabs`, `bookmarkPressedDuringDelayedPracticeIsCommittedOnTheNewRevision`, `librarySearchIntersectsGoalLevelAndVietnameseText`, `randomSpeakingPromptRespectsResultsAndPrefersUnfinishedLessons`, `todayBundledTopicsKeepExactPublicIDsAndSafeAudio`
- S: `testTopicMovesBetweenCardsAndBackWithoutAudio`, `testSpeakingStarterIsSeparateFromModelAnswer`, `testOfflineLoopAndResume`, `testBookmarkReviewAndTransferEntry`, `testTodayChoosesBundledTopicAndRestoresSelectedLessonAndLine`, `testTodayTopicCancelBusyGuardAndExactBookmarkAndProgress`

### W10 · Mẫu nghe và kiểm soát phát

- PARTIAL: Kết thúc thành công, lỗi, hủy, timeout và phát lại trên mô hình giả. Cần nghe bản thu, TTS và gián đoạn thật.
- Mã: `AudioPlaybackEnd`, `DeviceAudio`, `LearningServices`, `DevicePronunciationAudio`, `DeviceVoices`, `DeviceVoiceChoice`, `SampleAudio`, `LocalSpeech`, `VocaModel`, `Host`, `Arrays`
- U: `bundledSampleRequiresExactTextAndIntactBytes`, `playbackRequiresPositiveCompletionAndTerminalEventsAreOneShot`, `playbackStartFailureAndMissingCallbacksNeverComplete`, `playbackCancellationBeforeOrDuringPlaybackCannotBecomeSuccess`, `playbackWatchdogUsesEffectiveRateAndRejectsInvalidDuration`, `paceChangesOnlyTheReferenceNotTheTake`
- S: `testOfflineLoopAndResume`, `testDeniedMicLeavesStudyAvailable`

### W11 · Hội thoại và nhập vai

- PARTIAL: Gợi ý và kịch bản tự đặt, không giữ câu trả lời. Chưa xác nhận giọng nói hoặc đối thoại AI thời gian thực.
- Mã: `LearningDraft`, `LearningDraftSheet`, `LearningSession`
- U: `privateRoleplayHasScriptedFollowUpsAndNoPersistentCursor`, `learningCursorBookmarksAndTurnBounds`, `learningArchiveHasNoRepliesOrRecordings`
- S: `testQuickReplyRevealsModelWithoutStartingMic`, `testScriptedRoleplayAndEmptyDraftGuard`

### W12 · Phỏng vấn

- PARTIAL: Bộ có sẵn hoạt động ngoại tuyến. Người học có thể nhập tiêu chí riêng, xem đúng nơi nhận và nội dung rồi duyệt tạo 3/6 câu; câu nối bám câu trả lời đã duyệt. Có kiểm thử giả cho schema, chặn hồ sơ, đích ngoài phạm vi, lỗi và đổi cài đặt. Cần chạy UI trên Simulator, kiểm dịch vụ thật với dữ liệu được cho phép và xuất Files.
- Mã: `InterviewScreen`, `InterviewTurn`, `InterviewNotes`, `InterviewProfiles`, `InterviewBank`, `InterviewProfileStore`, `InterviewSession`, `InterviewTextReviewer`, `InterviewQuestionGenerator`, `InterviewTextRoute`, `InterviewQuestionSetup`
- U: `interviewProfilePinsQuestionOrderAcrossAllSettings`, `unavailableInterviewTrackPreservesTheSavedSelection`, `generatedInterviewQuestionsRequireCountVisibilityAndUniqueness`, `interviewReviewOnlyConsumesConfirmedTextAndOptionalOneLevelFollowUp`, `interviewPrivacyAndStaleProfileProtection`, `interviewTypedOnlyLeavesProfileAndPreviousAnswersOnDevice`, `interviewTypedReviewerRejectsChangedSettingsBeforeOrDuringRequest`, `interviewTypedReviewerEnforcesTheDisclosedFallbackAndTextResponse`, `interviewSetSendsOnlyTypedFieldsAndRunsAllThreeOrSixQuestions`, `interviewSetRejectsEmptyHiddenAndOversizeCriteriaWithoutImplicitProfile`, `interviewSetRequiresVisibleCriteriaButPreservesVietnameseCombiningMarks`, `interviewSetRejectsExpiredApprovalUnexpectedProviderAndInvalidSets`
- S: `testBankOpensBilinguallyWithoutSendingAnAnswer`, `testSoftwareInterviewCountsSkippedTurnsAndKeepsSummaryWhenExitIsCancelled`, `testTypedCriteriaCanCancelDisclosureWithoutStartingInterview`, `testTypedCriteriaRequirePreviewBeforeGeneratedRoundAndAdaptiveFollowUp`

### W13 · Buổi năm phút

- PARTIAL: Chặn bước kế trước khi nghe, hẹn ôn và nháp không được đồng bộ. Cần đủ bước qua ngày và khi mở lại trên máy. Có ca nghe/thu giả, gõ câu, hoàn tất, chọn ôn ngày mai, lên lịch với trung tâm thông báo giả và mở lại vẫn thấy ngày đã lưu.
- Mã: `LearningSession`, `LearningCatalog`, `ReviewReminder`
- U: `fiveMinuteReviewsUseLocalDaysAndHints`, `elevenGroupTransferRestoresLiveLearningBeforeAndAfterRestart`, `fiveMinuteCursorsAndDeadlineRemainIndependentAfterRoundTrip`
- S: `testRoutineRequiresListeningBeforeAdvancing`, `testFiveMinutePracticeFinishesAndRestoresTheScheduledReview`

### W14 · Tìm và mở nội dung

- PARTIAL: Nguồn có sẵn, kho công khai và điểm vào cá nhân. Chưa có tìm kiếm liên nguồn tương đương toàn web. Có ca tìm kiếm và mở bộ nhớ đệm sau lỗi làm mới bằng nhà cung cấp thử. Có kiểm tra giao nhau giữa truy vấn tiếng Việt, cấp và mục tiêu trong kho cài sẵn. Tìm câu ngoại tuyến vẫn mở đúng ID khi bản lưu Ôn tập không đọc được; không ghi hay che lỗi bản lưu.
- Mã: `LearningLibrary`, `LearningServices`, `PublicCurriculumScreen`, `SimulatorLessonFixtures`, `LocalReviewWorkspace`, `SimulatorReviewFiles`
- U: `nativeLearningProjectionAndWebBookmarkIDs`, `learningCatalogRejectsDuplicateIDsAndOversize`, `publicPagingSkipsDamagedRowsAndPreservesStableIDs`, `publicFailedRefreshNeverDiscardsTheLastGoodSnapshot`, `reviewSearchIsPagedAccentFriendlyAndNeverReusesStaleHits`, `publicLateTransportCannotPublishAfterCancelAndUnsupportedKindsNeverFetch`, `librarySearchIntersectsGoalLevelAndVietnameseText`, `bundledSearchRowsRemainReadableWithoutAPersonalReviewPage`
- S: `testTopicMovesBetweenCardsAndBackWithoutAudio`, `testPublicCatalogStartsOnBundledLessonsUntilUserFetches`, `testMyDocumentsEntryDoesNotAutomaticallyOpenFiles`, `testRefreshFailureKeepsLastGoodLessonsOpenable`, `testLibraryQueryOpensExactSentenceAndRestoresFilter`, `testLibraryFilmMatchOpensSpecificNonfirstCue`, `testLibraryFindsBundledSentenceWhenPersonalReviewCannotOpen`

### W15 · Đọc đoạn và từng câu

- PARTIAL: Đọc toàn đoạn và quay lại câu cũ; cần thử biên Unicode, tốc độ và bản ghi trên máy. Có ca đóng nháp đọc và quay về đúng câu có sẵn trong cùng tiến trình.
- Mã: `LearningDraft`, `LearningDraftSheet`, `LearningControls`
- U: `privatePracticeKeepsTitlesTogetherAndIncludesWholePassage`, `learningCursorBookmarksAndTurnBounds`
- S: `testReadingAllowsFullPassageAndReturnsToSentence`, `testReadingDraftCannotReplaceTheBundledLineOrPersistAfterClosing`

### W16 · Tài liệu học cá nhân

- PARTIAL: Kiểm kích thước, xem trước, xóa, phục hồi, chỉ mục hỏng và nguồn âm thanh. Chưa kiểm đủ Files, iCloud hoặc giao diện mọi bước. Có ca hủy xem trước, mở gói tạm và giữ tài liệu trước đó.
- Mã: `StudyDocumentsScreen`, `LabeledSwitchRow`, `StudyDocumentPractice`, `StudyDocuments`, `LocalStudyDocuments`, `OwnerLibrary`, `OwnerLibraryView`, `StudyDocumentReader`, `StudyDocumentAudio`, `SimulatorLessonFixtures`
- U: `siteLibraryUsesOnlyOwnerRoutesAndRejectsInvalidTracks`, `studyCancelsAStalledProviderWithoutBlockingTheLocalStore`, `studyDeadlineCompletesWithoutWaitingForProviderAndDoesNotPublish`, `studyPreviewKeepsOriginalAndRejectsSymbolicOrOversizedInput`, `studyStartupOnlyRemovesOwnedOrphansBeforeAndAfterIndexPublication`, `studyCleanupDoesNotGuessWhenIndexIsUnreadableOrFollowAnArchiveLink`, `studyPreindexSearchPreservesStableOrderingAndAllSixFieldsAtCapacity`, `studyConfirmedIsolationPreservesExactOldBytesAndLetsTheUserStartFresh`, `studyIsolationRechecksProofAndNeverOffersItForForeignFilesOrReadFailures`, `studyHashUsesWebUTF16AndJSONEscapes`, `studyBoundsAndWholeFileRejection`, `studyRestrictsOriginAndRejectsNonAudio`, `previewDoesNotSaveOrDeleteTheSourceAndStaleWritesFail`, `interruptedDeleteFinishesOnRelaunchAndKeepsUnrelatedFiles`, `studyPermissionDenialDoesNotTouchConfirmedPackOrMakeItRepairable`
- S: `testMyDocumentsEntryDoesNotAutomaticallyOpenFiles`, `testSpeakingStarterIsSeparateFromModelAnswer`, `testCancelPreviewThenOpenTemporaryPack`

### C07 · Năng lực kho cá nhân

- NOT_BUILT: Chỉ kiểm đường mở Tài liệu mà không tự gọi Files. Chưa có phiên native cho /study hoặc đường nhập từ kho máy chủ.
- Mã: `StudyDocumentsScreen`
- U: —
- S: `testMyDocumentsEntryDoesNotAutomaticallyOpenFiles`

### W17 · Ôn câu đã lưu

- PARTIAL: Gợi ý tiếng Việt, ẩn câu tiếng Anh và nút nghe đến khi hiện đáp án, mở đúng bài gốc, chấm và lưu lịch. Cần nghe thử giọng tiếng Anh trên iPhone; chưa xác nhận mọi đường đi từ thẻ máy chủ.
- Mã: `ReviewScreen`, `ReviewScreenHeader`, `ReviewEditor`, `ReviewProgressScreen`, `ReviewModel`, `ReviewOriginScreen`, `ReviewWorkspace`, `ReviewSchedule`, `LocalReviewWorkspace`, `SavedBookmarksScreen`
- U: `webReviewCadenceAndDSTBoundaries`, `bookmarksAndGradesSurviveReopeningAcrossTabs`, `missingRemoteRowsAreKeptButNeverMatchedToLocalSlots`, `reviewIgnoresBadSlotAndDuplicateUserCardIDs`, `reviewSearchIsPagedAccentFriendlyAndNeverReusesStaleHits`, `originResolvesEachKnownSentenceAndStarterButNotLookalikes`
- S: `testBookmarkReviewAndTransferEntry`, `testBookmarkOpensExactLineWithoutMovingLibrary`, `testReviewStartsWithSavedSentencesAndOpensActualPracticeActions`, `testTodayBookmarkSheetOpensExactLineThenRemovesItWithoutOpeningReview`, `testRecoveredBookmarksStayReadOnlyAndCanExport`

### W18 · Thẻ ghi nhớ

- PARTIAL: Đảo chiều, gõ lại, chấm có chủ đích, tìm và nhập trùng. Có ca tự tạo, hủy sửa, lưu sửa rồi mở lại, xóa và mở lại lần nữa. Ca chấm thẻ kiểm lịch mới và dữ liệu thẻ sau khi mở lại. Chưa đo thời gian lưu bộ thẻ lớn trên iPhone.
- Mã: `RecallCardView`, `ReviewScreen`, `ReviewSearch`, `ReviewSession`, `ReviewWorkspace`, `WebStudyBackup`, `ReviewSnapshotStore`
- U: `recallMatchesWebInBothDirectionsWithoutAssumingTranslationEquivalence`, `editsDoNotOrphanOrClobberSchedules`, `filesFlashcardImportShowsCountsAndMergesWithoutOverwriting`, `realOverdueCardsPrecedeNewStartersAndNeverCountAsNew`, `deckScopeAndSessionSkipNeverWriteGradesOrDueDates`, `reviewSearchIsPagedAccentFriendlyAndNeverReusesStaleHits`, `largeBackupSearchUsesOneOffUIIndexAndReturnsAPageOfStableHits`, `bookmarksAndGradesSurviveReopeningAcrossTabs`, `reviewSessionKeepsTheCardBeingAnsweredWhenAnotherFallsDue`, `reviewSessionDropsADeletedCardAndCountsRecall`, `reviewSessionLetsGoOfACardThatNoLongerNeedsAnAnswer`
- S: `testW06FlashcardsMergeNotReplaceAndReimportIsNoOp`, `testReverseRecallRequiresExplicitGradeAndClearsTypedAnswer`, `testManualFlashcardEditsCommitOnlyOnSaveAcrossRelaunch`, `testManualFlashcardDeletionRequiresConfirmationAndSurvivesRelaunch`

### W19 · Tiến độ và lịch sử

- PARTIAL: Lịch cục bộ và điểm chép sau khi mở lại. Còn kiểm đổi múi giờ, biên ngày và đồng bộ hai máy.
- Mã: `StudyNavigation`, `ReviewWorkspace`, `MediaDictationHistory`, `ReviewScreen`, `SpeaklyTopicArt`
- U: `webReviewCadenceAndDSTBoundaries`, `dictationStoreKeepsLatestCountsTracksAttemptKindAndNeverPersistsLearnerText`, `savedHistoryCannotDiscardPendingPracticeOrToggleImportedStars`
- S: `testBundledDictationRestoresScoreButNeverRestoresDraft`, `testOfflineLoopAndResume`, `testTodayTopicCancelBusyGuardAndExactBookmarkAndProgress`, `testLearningRoutesKeepBothCursorsWhenReturningToAnotherTab`, `testLibraryRailAndProgressUseWebOrderingAndRealLocalMetrics`

### N02 · Xin quyền nhắc ôn

- PARTIAL: Mặc định tắt, không tự xin quyền, kiểm phủ nhận và hủy bằng mô phỏng. Cần thay đổi quyền hệ thống thật. Có thêm ca chấm thẻ và cập nhật hạn ôn trong ứng dụng, không xin quyền hệ thống.
- Mã: `ReviewReminderModel`, `ReviewReminderSection`, `DeviceReviewNotifications`
- U: `reviewIsOptInAndReconcilesWithoutPrompting`, `reviewDenialOrRestrictionAlwaysFailsClosed`, `reviewDisableWinsOverDelayedPermissionOrScheduling`, `reviewOnlyClaimsSuccessForConfirmedScheduleAndPermission`, `sameDueInstantAdoptsTheChosenLocalHourAfterATimeZoneChange`
- S: `testSettingsProvideOptInReminderButNoInitialPrompt`, `testDueOnlyChangesAfterARealLocalGradeWithoutAlert`

### N03 · Lên lịch lời nhắc

- PARTIAL: Chọn một thời điểm sau hạn thật và không dùng thẻ mẫu chưa học. Không chứng minh iOS giao thông báo. Có thêm ca chấm thẻ và cập nhật hạn ôn trong ứng dụng, không xin quyền hệ thống. Ca Buổi 5 phút kiểm tra hẹn ôn từ ngày đã ghi vào kho cục bộ, chỉ dùng trung tâm thông báo giả.
- Mã: `ReviewReminder`, `DeviceReminderStore`, `ReviewReminderModel`
- U: `reviewClockAndLanguageReplaceOneDailyRequest`, `reviewLatestTimeWinsOverEarlierSchedule`, `dueOnlySchedulesNoEarlierThanTheRealDeadline`, `onlyScheduledReviewsCreateAnOptInOneShot`, `legacyReminderKeepsItsDailyPreference`, `sameDueInstantAdoptsTheChosenLocalHourAfterATimeZoneChange`, `fiveMinuteCursorsAndDeadlineRemainIndependentAfterRoundTrip`
- S: `testDueOnlyChangesAfterARealLocalGradeWithoutAlert`, `testFiveMinutePracticeFinishesAndRestoresTheScheduledReview`

### N04 · Thay đổi lịch

- PARTIAL: Kiểm quyền đến muộn, DST và giờ mới thắng giờ cũ. Cần kiểm sửa lịch giữa các thiết bị và dữ liệu thực. Có thêm ca chấm thẻ và cập nhật hạn ôn trong ứng dụng, không xin quyền hệ thống.
- Mã: `ReviewReminder`, `DeviceReviewNotifications`, `DeviceReminderStore`
- U: `reviewClockAndLanguageReplaceOneDailyRequest`, `reviewDisableWinsOverDelayedPermissionOrScheduling`, `reviewLatestTimeWinsOverEarlierSchedule`, `reviewPersistenceRejectsBadTimeOrCorruptPreferences`, `reviewWallClockSurvivesDSTAndTimeZoneChanges`, `sameDueInstantAdoptsTheChosenLocalHourAfterATimeZoneChange`
- S: `testDueOnlyChangesAfterARealLocalGradeWithoutAlert`

### N05 · Chạm lời nhắc an toàn

- PARTIAL: Định tuyến sau khi xử lý trạng thái bảo vệ; cần thử khóa máy, Focus, chưa mở app và đang thu âm thật. Phím tắt Siri (Bài hôm nay, Luyện 5 phút, Ôn tập) chờ cùng điều kiện an toàn; chưa thử trên iPhone.
- Mã: `SimulatorReviewReminder`, `StudyNavigation`, `ReviewReminderModel`, `StudyShortcutInbox`, `SpeaklyShortcuts`
- U: `reviewTapRoutingIsExplicitAndSurvivesColdStart`, `studyShortcutInboxKeepsOnlyTheLatestUntilConsumed`
- S: `testReminderWaitsForProtectedPreviewAndEntersReview`

### W20 · IPA và nghe phân biệt

- PARTIAL: Kiểm dữ liệu, đổi lựa chọn, chặn chấm lặp và dừng thu bằng bộ phát thử. Nút nghe ghi nguồn; ca nghe lỗi kiểm việc khóa đáp án và đổi cặp, còn bốn tốc độ dùng chung với trình phát. Cần kiểm nguồn loa, bộ đọc thiết bị và 26 cặp trên iPhone.
- Mã: `PronunciationScreen`, `ContrastPracticeView`, `PronunciationControls`, `PronunciationSession`, `PronunciationCatalog`, `BundlePronunciationLibrary`, `DevicePronunciationAudio`
- U: `frozenPronunciationLessonsDecode`, `malformedPronunciationDataDoesNotExposeInvalidSelection`, `ipaRequiresTheCurrentWordAndOnlyCountsOnce`
- S: `testPronunciationAndMediaOpenInTheLibrary`, `voiceFailuresAndCancellationNeverUnlockAnswers`, `pronunciationRecordingIsOptInBoundedAndClearedOnChange`, `testSoundPairFailedListenKeepsQuizLockedThenNewPairResetsIt`, `testRepeatResultRestoresExactWordAndOnlyClearsChangedTake`

### W21 · Từ dễ nhầm

- PARTIAL: Kiểm nội dung đóng gói và lối vào, không coi mở màn hình là bằng chứng cho hết bộ lọc và 130 từ. Có ca tìm từ bằng gợi ý tiếng Việt và đặt lại bản thu giả.
- Mã: `TrapPracticeView`, `PronunciationControls`, `PronunciationCatalog`
- U: `frozenPronunciationLessonsDecode`, `malformedPronunciationDataDoesNotExposeInvalidSelection`
- S: `testPronunciationAndMediaOpenInTheLibrary`, `testWordSearchUsesVietnameseCuesAndClearsTheTakeOnReset`

### W22 · Âm thanh từ, cụm, câu

- PARTIAL: Kiểm luồng máy phát thất bại hoặc bị hủy. Nghe riêng từng từ theo tốc độ đang chọn, tối đa tốc độ thường; không tính là đã nghe cả câu. Chưa đóng gói đủ 390 mẫu web; vẫn cần loa, tai nghe, chuyển đường âm thanh. Có ca tìm từ bằng gợi ý tiếng Việt và đặt lại bản thu giả.
- Mã: `BundlePronunciationLibrary`, `DevicePronunciationAudio`, `AudioPlaybackEnd`, `TodayWordPlayback`
- U: `playbackRequiresPositiveCompletionAndTerminalEventsAreOneShot`, `playbackStartFailureAndMissingCallbacksNeverComplete`, `playbackCancellationBeforeOrDuringPlaybackCannotBecomeSuccess`, `wordTokensRespectPunctuationContractionsAndNonEnglishTokens`, `wordPlaybackNeverMarksSentenceHeardOrWritesAndSharesBusyGate`
- S: `voiceFailuresAndCancellationNeverUnlockAnswers`, `testWordSearchUsesVietnameseCuesAndClearsTheTakeOnReset`, `testWordIsASeparateAccessibleListenActionAndDoesNotAdvanceOrUseMic`

### W23 · Trọng âm, âm cuối và nối âm

- PARTIAL: Kiểm dữ liệu, ID đáp án khi lọc và thử lại; cần nghe mẫu và kiểm khả năng khôi phục qua khởi động. Kiểm từng dạng hiển thị và xóa đáp án khi sang câu.
- Mã: `SoundPracticeView`, `PronunciationControls`, `PronunciationSession`, `PronunciationCatalog`
- U: `frozenPronunciationLessonsDecode`, `drillOptionsKeepTokenIDsWhenFilteringAndRetrying`, `drillFeedbackNamesTheWordWithoutChangingSentencePunctuation`
- S: `testPronunciationAndMediaOpenInTheLibrary`, `testEverySoundModeRevealsTheExactTargetAndClearsItOnAdvance`

### W24 · Tiếng Anh công việc

- PARTIAL: Chuẩn hóa, không hiện đáp án hoặc phát âm sớm. Không phải thư viện MP3 riêng.
- Mã: `LearningLibrary`, `LearningControls`, `LearningSession`
- U: `nativeLearningProjectionAndWebBookmarkIDs`, `learningGapAnswersRespectWebNormalization`
- S: `testVocabularyDoesNotLeakAnswerUntilReveal`

### W25 · Nghe chép và nghe hiểu

- PARTIAL: So từ, nhóm ý và yêu cầu hai lượt nghe; mở được hai bài không đồng nghĩa đã phát audio thật.
- Mã: `AdvancedListening`, `AdvancedPracticeScreen`, `AdvancedPractice`
- U: `v60PackAndShapeGuard`, `alignmentAndChunkBoundaries`, `gistNeedsTwoPlaysAndKeepsHelpFlag`
- S: `testAllAdvancedModesOpenWithoutPermission`

### W26 · Phân biệt và nhại âm

- PARTIAL: Kiểm cấu trúc bài và nút bắt đầu, không tự xin mic. Ca thu giả kiểm giọng mẫu chỉ bắt đầu sau khi mic được cấp quyền và dừng khi kết thúc hoặc bị gián đoạn. Ca này cũng kiểm khi máy thiếu giọng mẫu. Chưa đo độ trễ hoặc chất lượng shadowing.
- Mã: `AdvancedSounds`, `DeviceAdvancedShadow`, `AdvancedPractice`, `PronunciationScreen`
- U: `v60PackAndShapeGuard`, `alignmentAndChunkBoundaries`
- S: `testAllAdvancedModesOpenWithoutPermission`, `pronunciationRecordingIsOptInBoundedAndClearedOnChange`, `leavingAPronunciationScreenKeepsTheTake`

### W27 · Kể lại và tìm thông tin

- PARTIAL: Giữ bấm giờ không cần mic. Có thể ghi đủ 240/180/120 giây và lượt chuyển, hoặc 30 giây ở nhịp ngắn; bản ghi gần nhất chỉ ở RAM để nghe lại, không đưa vào chép lời/AI. Đã có ca PCM đa tốc độ và kiểm thử giao diện; cần đo mic, Bluetooth, nghe lại, khóa máy và áp lực bộ nhớ trên iPhone.
- Mã: `AdvancedSpeaking`, `AdvancedPractice`, `IdleTimerScope`, `RetellBuffer`, `RetellTake`
- U: `allGapBranchesRequireAValidAgreementInBothRoles`, `retellBothPacesAndOptionalNotes`, `retellEveryRoundProducesExactlyItsDurationAndBoundsReplayMemory`, `retellEarlyStopRetainsFractionTimingAndRejectsEmptyOrSilentCapture`
- S: `testAllAdvancedModesOpenWithoutPermission`, `testInformationGapRetriesThenReversesRoles`, `testRetellOffersFullFourMinuteRecordingButTimerNeverRequestsMicrophone`, `retellRecorderStartsOnlyAfterPermissionAndStopsBeforeReplay`

### C08 · Đánh giá âm vị

- CONTRACT: Chấm tại máy với Pronunciada cho 71 mẫu đọc. Kiểm giới hạn đầu vào tách riêng kiểm chất lượng trên iPhone.
- Mã: `PhoneScore`, `ReviewWaveConversion`, `LearningSession`
- U: `localSoundScoringRejectsSilenceAndLongTakesWithoutSendingAudio`
- S: —

### C09 · Đo và xét duyệt mô hình

- NOT_BUILT: Chưa đo sai số, độ trễ và bộ nhớ trên iPhone. Xác nhận dữ liệu tổng hợp trên WebKit không thay thế phép đo đó.
- Mã: —
- U: —
- S: —

### N06 · Quyền mic và các lượt thu

- PARTIAL: Bộ đệm và PCM tổng hợp, từ chối mic, thu lại hỏng giữ bản tốt. Cần đo mic, tệp và quyền hệ thống thật.
- Mã: `CaptureBuffer`, `DeviceAudio`, `TestAudio`, `Take`, `MicLevel`, `ReviewWaveConversion`, `RecordingRequestState`
- U: `microphoneMeterSeparatesSilenceFromSpeech`, `microphoneLevelFollowsTheLatestBlockAndRestsAtZero`, `fullLengthSyntheticTakeUsesLeftChannelAndStopsAtNinetySeconds`, `nonFiniteInputAndShortCapturesAreNotSuccessfulTakes`, `boundedMonoInputHonorsStrideAndCapacity`, `previousTakeSurvivesInterruptionAndQuietRetry`, `firstTakeCutShortByACallIsKeptAndLeavingOnPurposeStillDiscards`, `fullBufferEndsTheAttemptAndDoesNotRestart`, `windowsBoundEverySupportedHardwareRate`, `selectedWindowReachesRecorderAndStopsAtCapacity`, `acceptOnlyBoundedAudibleMonoPCMBeforeNetwork`, `deviceRatesConvertBeforeSubmission`
- S: `testOfflineLoopAndResume`, `testDeniedMicLeavesStudyAvailable`, `testC13C15FailedRetryKeepsOldTakeLocalAndFreshTakeNeedsConsent`

### N07 · Gián đoạn âm thanh

- PARTIAL: Gián đoạn, timeout và không tự nối lại được kiểm ở logic. Cuộc gọi, tai nghe và Bluetooth cần máy thật.
- Mã: `DeviceAudio`, `Take`, `AudioPlaybackEnd`
- U: `previousTakeSurvivesInterruptionAndQuietRetry`, `fullBufferEndsTheAttemptAndDoesNotRestart`, `playbackStartFailureAndMissingCallbacksNeverComplete`, `playbackCancellationBeforeOrDuringPlaybackCannotBecomeSuccess`, `playbackWatchdogUsesEffectiveRateAndRejectsInvalidDuration`
- S: —

### C10 · So câu trên thiết bị

- PARTIAL: Sau khi ghi, chép trên máy hoặc tự gõ; chỉ câu mẫu mới có số từ và % khớp. Tự chép mặc định tắt. Bật cho câu hiện tại hoặc chọn lưu tùy chọn chép các bài đọc theo. Bản chép và câu mẫu ở lại trên máy. AI chỉ nhận câu nhập riêng sau khi người học xác nhận. Không chứng minh Speech hoạt động ngoại tuyến trên mọi máy.
- Mã: `LocalTranscript`, `DeviceTranscript`, `OfflineFeedback`, `LocalTakeFeedback`, `TranscriptCoach`
- U: `localFeedbackComparesWordsAndRefusesAnEmptyOrOversizedDraft`, `onlyCompleteBoundedPCMFromTheRecorderIsEligibleForLocalSpeech`, `transcriptionRequiresAnExplicitActionAndNeverAttachesToTheNextSentence`, `localMatchReportsReferenceCountAndPenalizesExtraWords`, `localASRAcceptsFortyFiveSecondsButNeverTruncatesALongerTake`, `localMatchUsesOnlyScriptedLinesIncludingDraftsAndRoutineShadowing`, `localAnswerRemainsEditableAfterDenialSilenceAndReplay`, `localAutoUsesPriorConsentAndIgnoresRetakesClosedViewsAndOldPlayers`, `readAlongPreferenceOnlyChecksScriptedTakesOnceWithoutPermissionUI`
- S: `testLocalSpeechUnavailableKeepsTypingAndPlayback`, `testFastLocalMatchEditsReplayAndOptInOnlyOnTheSamePrompt`, `testQuickReplyRehydratesAnEditableTranscriptWithoutScoringTheQuestion`, `testDocumentAdapterTranscribesShadowButDoesNotGradeFreeResponse`

### W28 · Cấu hình nhà cung cấp

- PARTIAL: Kiểm nguồn, danh sách mô hình cố định, tắt và xóa khóa giả. Bản thử kiểm lời mời, gia hạn và chuyển yêu cầu văn bản bằng máy chủ mô phỏng. Chưa kiểm quota thật hoặc mở lời mời trên thiết bị đã ký. Có ca quyền chữ, bản thu và đọc mẫu riêng, dừng giọng giả lập.
- Mã: `AISettingsScreen`, `LabeledSwitchRow`, `AIClient`, `PersonalAI`, `AIKeyVault`, `ManagedTextChannel`
- U: `relaunchRestoresOnlyTheAISwitchAndProviderWithOpenedKeys`, `retiredGeminiModelKeepsSavedKeys`, `saveKeysPerProviderWithoutSavingAIOrSharingPermissions`, `uncertainRemovalDisablesAndQuarantinesKeys`, `restoreRevalidatesOriginsAndLimits`, `personalAIRestrictsEndpointsAndBinding`, `personalAIHonorsGlobalAndProjectCooldownOnProbeAndReentry`, `personalAIListingOnlyAcceptsPinnedGenerateModels`, `managedActivationIsExplicitAndBindsOnlyTextToSpeakly`, `managedFallbackNeedsConsentAndDoesNotEnableAudio`, `managedSessionRestoresWithoutNetworkAndRefreshesOnlyWhenNeeded`, `managedInvalidResponsesAndRevokedSessionsSendNoExtraText`, `managedForgetClearsGrantAndInvalidatesPriorRevision`, `managedClearAllDisablesPersonalKeysEvenWhenDeleteFails`, `managedRoutesRejectDestinationChangesAndInvitesReadLocally`, `managedSelectionLeavesBYOKAndItsRecordingGrantIndependent`, `managedExpiredGrantNeverSilentlySwitchesToPersonalKeys`, `enteredTesterCodeRestoresAfterLongIdleAndTransientFailureWithoutRepeatingEnrollment`, `missingOrAmbiguousEnrollmentDoesNotBecomePermanentAndTypedSecretsStayLocal`
- S: `testKeyRemovalRequiresConfirmationButDisablingDoesNot`, `testTextRecordingAndVoiceConsentAreDistinctAndVoiceCanStop`, `testExpiredBetaOffersExplicitPersonalTextOrForgetWithoutSending`, `testTesterEntersOneCodeWithoutProviderKeyAndCanCancelBeforeActivation`

### C11 · Đích nhận khóa cá nhân

- PARTIAL: Giới hạn đích, chuyển hướng và liên kết khóa được mô phỏng. Không gửi khóa thật hay xác nhận từng dịch vụ.
- Mã: `AIHTTP`, `PersonalAI`, `AIKeyVault`, `ManagedTextChannel`
- U: `personalAIRestrictsEndpointsAndBinding`, `personalAIRejectsRedirectMalformedOrBillingWithoutFallback`, `personalAIListingOnlyAcceptsPinnedGenerateModels`, `restoreRevalidatesOriginsAndLimits`
- S: `testKeyRemovalRequiresConfirmationButDisablingDoesNot`

### N08 · Keychain và dữ liệu riêng

- PARTIAL: Kiểm quyền nhớ, cách ly và xóa bằng dữ liệu thử. Còn khóa máy, nâng cấp và vòng đời Keychain sau ký.
- Mã: `AIKeyVault`, `AISettingsScreen`
- U: `saveKeysPerProviderWithoutSavingAIOrSharingPermissions`, `uncertainRemovalDisablesAndQuarantinesKeys`, `restoreRevalidatesOriginsAndLimits`
- S: `testKeyRemovalRequiresConfirmationButDisablingDoesNot`

### C12 · Hạn mức và quay vòng

- PARTIAL: Giới hạn theo nhóm, thử lại sau lỗi và khóa riêng. Không suy ra quota thật của dự án.
- Mã: `AIResponseFailure`, `PersonalAI`, `AIRecovery`
- U: `personalAIHonorsGlobalAndProjectCooldownOnProbeAndReentry`, `personalAITextFallbackHasTwoGeminiAttemptsThenGroq`, `personalAIIndependentProjectAndGlobalThrottling`, `newRecordingBypassesCooledIndependentSlotBeforePinningWithoutGroqLeak`, `sharedQuotaNeverAttemptsAnotherRecordingKeyDuringCooldown`
- S: `testC15C20ErrorShowsNoPreviewAndManualRetryCanSucceed`

### C13 · Đồng ý gửi bản ghi

- PARTIAL: Tách quyền chữ và âm thanh, từ chối bản cũ và yêu cầu đồng ý lại. Chỉ sử dụng dữ liệu tổng hợp. Có ca quyền chữ, bản thu và đọc mẫu riêng, dừng giọng giả lập.
- Mã: `AIRecordingReviewView`, `RecordingRequestState`, `CloudReview`
- U: `authorizedHandoffSendsAudioOnlyUntilTranscript`, `textGrantAloneNeverAllowsRecordingRecovery`, `completedCloudResultSurvivesPlaybackButNotConsentRevocation`, `noConsentOrInvalidAudioStopsAtFirstProvider`, `personalAIRespectsRegionConsentAndSeparateRecordingPermission`, `recordingConsentRejectsCanceledOrOldTakeAfterAFailedRetake`
- S: `testC13C15FailedRetryKeepsOldTakeLocalAndFreshTakeNeedsConsent`, `testC13C16SameTakeFeedbackSurvivesCompareAndReplayButNotSentenceChange`, `testTextRecordingAndVoiceConsentAreDistinctAndVoiceCanStop`

### C14 · Thứ tự dự phòng

- PARTIAL: Kiểm bốn lượt, thời gian chờ và chỉ chuyển chữ khi đã chép. Nhà cung cấp giả kiểm việc dừng đúng lượt trên Simulator; chưa chứng minh dịch vụ thật hay toàn bộ nhánh lỗi.
- Mã: `AIRecovery`, `CloudReview`, `CloudWire`, `SimulatorRecordingFallback`
- U: `recordingStopsAfterFourTurnsAndResumesWithTextOnly`, `recordingTimesOutWithoutFifthTurn`, `recordingRetryHonorsLongerGroqDelay`, `primaryGroqUsesMultipartWhisperAndTextOnlyCoaching`, `authorizedHandoffSendsAudioOnlyUntilTranscript`, `finalGeminiUsesOnlyTextAndHonorsLongerRetryAfter`
- S: `testC14FullRecordingFallbackKeepsTheTranscriptAndStopsAfterAuthorizedTurns`

### C15 · Lỗi, hủy và giới hạn thời gian

- PARTIAL: Lỗi 503, chặn kết quả cũ, ngân sách tổng và tắt AI. Không giả định lỗi mạng thật tương đương toàn bộ nhánh giả.
- Mã: `AIResponseFailure`, `PersonalAI`, `AIRecovery`, `RecordingRequestState`
- U: `recordingDoesNotScheduleLargeRetryOrShareAfterRevocation`, `recordingWillNotStartAWaitOrAnotherProviderBeyondTheSharedBudget`, `recordingBudgetIncludesPreparationAndCheckingResults`, `personalAIRejectsRedirectMalformedOrBillingWithoutFallback`, `personalAIRevocationCancelsBeforeRetryEvenWithLateResult`, `finalCallCannotOutliveOneEndToEndRecordingBudget`, `recordingConsentRejectsCanceledOrOldTakeAfterAFailedRetake`, `recordingLateSuccessCannotAttachToANewSentenceEvenWithoutViewCancellation`
- S: `testC15C20ErrorShowsNoPreviewAndManualRetryCanSucceed`, `testC15C20StopPreventsAStaleLesson`, `testC13C15FailedRetryKeepsOldTakeLocalAndFreshTakeNeedsConsent`, `testTextRecordingAndVoiceConsentAreDistinctAndVoiceCanStop`

### C16 · Chép lời, nhận xét và Live

- PARTIAL: Kiểm PCM, phản hồi đến muộn và hợp đồng kết nối bằng dữ liệu thử. Mic Live và phản hồi theo lượt cần kiểm trên iPhone với khóa cá nhân.
- Mã: `CloudReview`, `CloudWire`, `LiveInput`, `LiveDriver`, `LiveSocket`, `LiveConversation`, `LiveMicrophone`, `LiveWire`, `LiveReply`
- U: `liveReplyReadsTheReplyFieldAndRejectsOtherJSON`, `primaryGoogleHearsTakeButRecognizerGetsNoHint`, `primaryGroqUsesMultipartWhisperAndTextOnlyCoaching`, `rejectMalformedOrCredentialEchoBeforeHandoff`, `completedLiveTurnCountsOnceWithoutExposingLocalAudio`, `liveMicrophoneProducesBoundedContiguousPacketsAcrossInputRates`, `liveOneShotNeverPromotesDraftOrUsesKeyInURL`, `liveRequiresExplicitGrantAndFreshForegroundRoute`, `liveBufferIncludesInFlightFrameAndFailsClosedOnOverrun`, `liveRejectsWrongPCMAndRedirectOrRelayTickets`, `liveCancellationDoesNotFinishOrReplay`, `liveKeyRemovalClosesActiveSocket`, `liveOnlyStableFinalAndNoCredentialEcho`, `liveSetupAndFinalDeadlinesCloseSocketWithoutAutomaticRetry`, `liveThrottleNeverOpensSocketOrFallsBack`, `recordingLateSuccessCannotAttachToANewSentenceEvenWithoutViewCancellation`
- S: `testC13C16SameTakeFeedbackSurvivesCompareAndReplayButNotSentenceChange`

### C17 · Giọng đọc trực tuyến

- PARTIAL: Kiểm cho phép từng lượt, WAV hữu hạn và không tự chuyển giọng khác. Nghe mẫu chỉ dùng giọng trực tuyến được chọn trong phiên; chưa kiểm bước chuyển sang giọng máy và âm thanh thật. Cần thử dịch vụ và đường phát thật. Có ca quyền chữ, bản thu và đọc mẫu riêng, dừng giọng giả lập.
- Mã: `AISpeechButton`, `AISpeechService`, `AIVoice`, `LabeledSwitchRow`, `SampleVoiceNote`
- U: `onlineVoiceRequiresFreshExplicitPermissionAndUsesOnlyText`, `refusingOversizeTextAndAvoidingVoiceFallback`, `voiceModelsOnlyPlayCompleteBoundedWAV`, `lessonSamplesRequireSelectedVoiceAndNeverRepeatAPaidRequest`, `lessonSamplesStopWithAIAndDoNotPauseTextOnTheSameKey`, `slowLessonSamplesShareOneWaitThenUseTheDeviceVoiceForAWhile`, `deviceVoiceNeverPicksARoboticOneByListOrder`
- S: `testTextRecordingAndVoiceConsentAreDistinctAndVoiceCanStop`

### W29 · Trợ lý hướng dẫn

- PARTIAL: Hướng dẫn có sẵn, IPA và chỉ dùng ngữ cảnh khi cần. Kiểm gợi ý trên máy đổi theo bốn tab và màn Nâng cao, không gửi câu hỏi khi chạm. Chưa đánh giá độ đúng của câu trả lời thật.
- Mã: `NativeAssistantScreen`, `StudioGuide`, `SpeechDictation`, `DeviceSpeechDictation`
- U: `assistantSeparatesOfflineHelpAndDraftsFromLanguageRequests`, `assistantDoesNotInventScreenStateOrIPA`, `assistantUsesObservedStepsAndDoesNotGuessWhenContextIsMissing`
- S: `testW29C19NoKeyKeepsOfflineHelpAndDraftWithoutSending`, `testW02C18AssistantEnglishIPADoesNotInventPageContext`, `testCaptureBundledRootsAndAssistant`, `testAssistantKeyboardAndRotationKeepActionsAndSentenceReachable`, `testOfflineGuideQuickTipsMatchActiveTab`

### C18 · Từ yêu cầu đến bản nháp

- PARTIAL: Kiểm số mục và trình độ, không gửi khi chưa bấm, giới hạn số lượng. Kiểm ô nhập riêng cho AI trong phiên thử nghiệm. Ô bắt đầu trống, cho xem trước và chỉ gửi câu đã xác nhận. Xóa bản chép sẽ đóng phần góp ý. Chưa chạy dịch vụ thật.
- Mã: `NativeAssistantScreen`, `StudioGuide`, `StudioRoute`, `SimulatorStudioAI`, `TranscriptCoach`
- U: `assistantSeparatesOfflineHelpAndDraftsFromLanguageRequests`, `assistantDoesNotInventScreenStateOrIPA`, `assistantUsesObservedStepsAndDoesNotGuessWhenContextIsMissing`, `assistantPreservesExplicitTopicQuantityAndCEFRWithoutChangingTheRequestedMode`
- S: `testW29C19NoKeyKeepsOfflineHelpAndDraftWithoutSending`, `testC18C19AssistantDraftRequiresCorrectingAnOversizedTopicBeforeGeneration`, `testW02C18AssistantEnglishIPADoesNotInventPageContext`, `testC18C19AssistantDraftExplicitlyGenerateThenSaveAndReopen`, `testC18ManagedTranscriptCoachingRequiresApprovalAndClearsOnEdit`

### C19 · Tạo bài luyện

- PARTIAL: Bộ mẫu mười loại, sinh, lưu và mở lại một dạng bằng nhà cung cấp mô phỏng. Chưa thao tác đủ mười dạng ở mọi mức. Ca nghe trước kiểm ẩn/hiện từ, đổi mục, giọng thiết bị mô phỏng và mở lại bài. Luồng nghe chép và bài hát tạo bằng fixture cũng có các ca giao diện riêng; không chứng minh toàn bộ mười luồng.
- Mã: `NativeStudioScreen`, `StudioExerciseScreen`, `StudioExercise`, `StudioShelf`, `LocalStudioShelf`
- U: `savedStudioScenarioStartsWithItsValidatedPromptAndNeverBecomesAnotherMode`, `studioFixturesNormalizeAllTenV60Modes`, `studioRejectsPoisonedFieldsAndDropsUntrustedMetadata`, `studioFilePreviewAndLocalShelfStaySeparate`, `assistantPreservesExplicitTopicQuantityAndCEFRWithoutChangingTheRequestedMode`
- S: `testW29C19NoKeyKeepsOfflineHelpAndDraftWithoutSending`, `testC18C19AssistantDraftRequiresCorrectingAnOversizedTopicBeforeGeneration`, `testC18C19AssistantDraftExplicitlyGenerateThenSaveAndReopen`, `testC21GeneratedDictationValidatesThenChecksAndRevealsOneSentence`, `testC21GeneratedSongStopsBackerAndShowsRecoverablePlaybackError`, `testC19TopicListHidesAnswersUntilRevealedAndResetsOnSelection`

### C20 · Giới hạn chủ đề

- PARTIAL: Chia lô, từ trùng, dữ liệu sai, hủy và sửa 51 về 50. Chưa chứng minh hết dung lượng thiết bị.
- Mã: `StudioExercise`, `NativeStudioScreen`
- U: `studioRejectsPoisonedFieldsAndDropsUntrustedMetadata`, `studioBatchesAndNeverPublishesPartialOrDuplicateLessons`, `studioCancellationAfterOneBatchStopsBeforeSendingAnother`, `studioValidatesLiveTopicCountWithoutReusingAnEarlierValue`, `assistantPreservesExplicitTopicQuantityAndCEFRWithoutChangingTheRequestedMode`
- S: `testC18C19AssistantDraftRequiresCorrectingAnOversizedTopicBeforeGeneration`, `testC15C20ErrorShowsNoPreviewAndManualRetryCanSucceed`, `testC15C20StopPreventsAStaleLesson`

### C21 · Nghe chép, bài hát và phỏng vấn từ AI

- PARTIAL: Kiểm mẫu từng loại, giai điệu và cấu trúc phỏng vấn. Chưa có chuỗi hội thoại tự sinh và hồ sơ động như web. Mẫu ngoại tuyến: bỏ phản hồi song ngữ lỗi, chấm từng câu, dừng nhạc và phục hồi khi phát lỗi; không xác nhận dịch vụ hoặc âm thanh thật.
- Mã: `StudioExerciseScreen`, `MediaMelody`, `InterviewTextReviewer`, `SimulatorStudioAI`, `SimulatorStudioMedia`
- U: `studioFixturesNormalizeAllTenV60Modes`, `mediaMelodyMatchesWebBeatAndRests`, `mediaMelodyRejectsInvalidScores`, `generatedInterviewQuestionsRequireCountVisibilityAndUniqueness`, `interviewReviewOnlyConsumesConfirmedTextAndOptionalOneLevelFollowUp`, `interviewTypedOnlyLeavesProfileAndPreviousAnswersOnDevice`, `interviewTypedReviewerEnforcesTheDisclosedFallbackAndTextResponse`
- S: `testC21GeneratedDictationValidatesThenChecksAndRevealsOneSentence`, `testC21GeneratedSongStopsBackerAndShowsRecoverablePlaybackError`

### W30 · Học theo phim

- PARTIAL: Kiểm dữ liệu, ID và cửa vào. Chưa xác minh âm thanh gốc, xuất WAV hay điều chỉnh mốc qua mọi màn hình. Kiểm nhãn, thay câu và thao tác thông thường; không chứng minh phát thật hoặc VoiceOver.
- Mã: `MediaFilmScreen`, `MediaLibrary`, `MediaPracticeScreen`, `DeviceMediaService`, `MediaSpeakingTurn`
- U: `filmPhraseSelectionPreservesWebSuggestionsAndRepeatedWords`, `mediaExportDecodesAndCoversPublicExercises`, `publicTopicsCannotShiftBundledBookmarksOrClipPositions`, `mediaCardOriginsRoundTripWithoutPathsOrExternalLinks`
- S: `mediaProgressCountsFirstValidManualOrTimedTakeOnly`, `testPronunciationAndMediaOpenInTheLibrary`, `testFilmChangesCueWithoutMixingItsTranscriptOrTranslation`, `testLibraryFilmMatchOpensSpecificNonfirstCue`, `testFilmDictationOpensSelectedCueAndReturnsToSameFilmLine`, `testContextualFilmErrorClearsTheReviewDueCountWhenRetriedExactly`

### W31 · Video và phụ đề cục bộ

- PARTIAL: Kiểm chữ ký tệp, SRT/VTT, mốc và dọn dẹp. Cần nhập thật với Files, codec, thiếu dung lượng và nhiều tệp trùng tên. Bộ chọn giả kiểm hủy, mở WAV/VTT, rồi dùng nút về đúng câu cũ khi tệp thay thế quá lớn. Ca hai video cài đúng một nguồn mẫu vào kho thử, nhập và lưu nguồn kia qua giao diện, rồi khởi động lại để tìm cùng lời thoại, mở đúng từng video và kiểm mốc khác nhau mà không tải trình phát.
- Mã: `LocalMediaScreen`, `LocalCueMarks`, `LocalTrack`, `DeviceLocalMediaService`, `LocalMediaCleanup`, `SimulatorMediaChoice`, `SimulatorMediaFiles`, `SimulatorMediaPicker`, `MediaShelf`, `MediaShelfBrowser`
- U: `localCueMarksAreExplicitAndAudioScoped`, `localCueMarksRejectBadIndicesNamesVersionsAndDuplicateTimes`, `mediaSweepChecksExactLayoutAndDoesNotFollowSymlinks`, `explicitlyClearingUnreadableBookmarkIndexCannotDeleteUserFiles`, `localTrackRejectsInvalidInputBeforeUse`, `localTrackPreservesSpeakerChangesAndStopsAtSentenceEnd`, `localTrackVTTAllowsSettingsAndBoundsOffsets`, `localTrackSniffsContainerSignaturesRatherThanExtensionOnly`, `savedMediaSearchOpensTheRightSourceAndLineAfterRestart`, `localMediaPickerRejectsStaleAndCancelledTicketsWithoutChangingTheOtherSlot`
- S: `testW31LocalImportValidThenBadReplacementKeepsLessonAndCanClose`, `testSavedLocalLineCanBeFoundInLibraryAfterRelaunch`, `rejectedSavedMediaCandidateKeepsOriginalOpenAndPlayableByID`, `testLibrarySameCaptionInTwoVideosRestoresOnlyTheChosenSourceWithoutAPlayer`

### C22 · Trình phát YouTube

- PARTIAL: Kiểm ID, URL và định danh ứng dụng. Chưa kiểm mã nhúng trên bản ký, lỗi 153 hoặc quyền truy cập. Tách việc mở phụ đề khỏi khởi chạy trình phát.
- Mã: `YouTubePlayer`, `YouTubeClip`
- U: `youTubeCanonicalURLDropsTrackingAndPlaylistData`, `youTubeRejectsSpoofedHostsAmbiguousIDsAndHTML`, `youTubeReferrerTracksInstalledIdentifier`
- S: `testCaptionsEntryIsSeparateFromStartingTheYouTubePlayer`

### C23 · Nguồn phụ đề

- PARTIAL: Nhận tệp/dán SRT/VTT và lưu khi người học chọn. Có thể nhờ Gemini (khóa riêng) tạo phụ đề cho từng đoạn 2 phút: chỉ gửi link video và mốc, không chuyển sang Groq; phản hồi được kiểm rồi đi qua cùng bộ nhập VTT. Chưa thử với dịch vụ thật. Tách việc mở phụ đề khỏi khởi chạy trình phát. Ca ôn video chỉ chuẩn bị nguồn có sẵn trong fixture; người học gõ và chấm cả hai lượt, khởi động lạnh khi còn đúng một lỗi và kiểm số ở Hôm nay/Ôn tập đều về 0 sau khi sửa đúng.
- Mã: `YouTubeCaptionsView`, `YouTubeCaptions`, `YouTubeAICaptions`, `YouTubeAICaptionsPanel`
- U: `youTubeAICaptionsShiftValidRowsAndRenderImportableVTT`, `youTubeAICaptionsRejectMalformedEmptyAndOutOfRangeReplies`, `youTubeAICaptionsSendOnlyTheVideoAndExcerptToGemini`, `youTubeAICaptionsNeverFallBackAfterGeminiFails`, `youTubeCaptionGroupsKeepContiguousCuesAndCoverLaterTimestamps`, `youTubeCaptionsDropVTTNotesMarkupAndExactDuplicateOnly`, `youTubeCaptionAlignmentDoesNotSeekBeforeZeroOrBeyondCeiling`, `youTubeCaptionInputIsBoundedAndMalformedDataFailsClosed`, `savedVideoRestoresOnlySanctionedVideoIdentityAndExactCues`, `privateMediaRetryCountAndQueueStayInSyncForFileAndSpecificVideoScene`
- S: `testCaptionsEntryIsSeparateFromStartingTheYouTubePlayer`, `testSavedVideoMistakeReopensInReviewAndClearsWithoutLoadingYouTube`

### C24 · Chia cảnh

- PARTIAL: Kiểm ranh giới và không ghép cảnh rời. Không phải phân đoạn AI hoặc kiểm nhạc/tạp âm. Mẫu VTT có cảnh sau phút thứ hai; không tua khi thiếu trình phát.
- Mã: `YouTubeCaptions`, `SimulatorMediaChoice`, `SimulatorMediaFiles`, `SimulatorMediaPicker`
- U: `youTubeCaptionGroupsKeepContiguousCuesAndCoverLaterTimestamps`, `youTubeCaptionShortFragmentsAreStillAvailableWithoutFalseScene`, `youTubeCaptionsStayWithinThirtySecondsAndDoNotOverlap`, `youTubeCaptionAlignmentDoesNotSeekBeforeZeroOrBeyondCeiling`, `youTubeCaptionInputIsBoundedAndMalformedDataFailsClosed`, `localCaptionSceneBoundsAreInclusiveWithoutBorrowingAdjacentSpeech`, `savedTimedSceneResumesItsExactBoundsButACaptionHitOpensOnlyThatLine`
- S: `testC24CaptionsRenderContiguousScenesBeyondTwoMinutesAndGatedSeek`

### W32 · Nghe chép và ôn lỗi

- PARTIAL: Giữ điểm và vị trí sai. Có thể tạo thẻ từ từ trong bài nghe và tự nhập nghĩa. Cần đối chiếu thêm nguồn có quyền và ghép nhiều câu.
- Mã: `MediaDictationScreen`, `MediaDictation`, `DictationCorrections`, `DictationBlanks`, `DictationBlanksView`, `MediaDictationHistory`, `LocalMediaDictationHistory`
- U: `dictationUsesReferenceIndicesAndExtraOnlyMistakesStayQueued`, `dictationReviewUsesEditKindsNotRoundedScore`, `dictationStoreKeepsLatestCountsTracksAttemptKindAndNeverPersistsLearnerText`, `dictationTransfersSanitizeUnsafeIDsAndPreserveUnrelatedGroups`, `dictationOnlyUnsupportedMistakesCannotClearQueueAndAllPublicExercisesMatch`, `mediaWordComparisonUsesWebNormalization`, `mediaWordComparisonPreservesExactWords`, `mediaOversizedInputFailsBeforeAlignment`, `bundledDictationTurnSealsGradedAnswerAgainstDuplicateAndLateKeyboardWrites`, `dictationBlanksOfferEveryAnswerOnceAndGradeEqualWordsAlike`, `dictationBlanksStayShortAndIgnorePositionsOutsideTheLine`, `dictationBlanksKeepPunctuationWithoutScoringIt`, `dictationMarksOnlyTheMissedCopyOfARepeatedWord`
- S: `testBundledDictationRestoresScoreButNeverRestoresDraft`, `testMissedWordCardStartsFromReferenceAndRequiresMeaning`, `testFilmDictationCanBeFilledByTappingWordsWithoutAKeyboard`

### W33 · Bài hát

- PARTIAL: Kiểm giai điệu, biên nhịp, đáp án và làm lại đúng bài hát. Có thể tạo thẻ đã điền cụm từ, nghĩa và ví dụ. Cần nghe và kiểm đồng bộ sau tua thật.
- Mã: `MediaSongScreen`, `MediaMelody`, `DeviceMediaService`
- U: `mediaMelodyMatchesWebBeatAndRests`, `mediaMelodyRejectsInvalidScores`, `everyBundledInstrumentalLineMatchesItsSampleRangeInTheFullMelody`
- S: `testSongClozeExplainsMistakesAndResetKeepsTheSameSong`, `testSongPhrasePrefillsFlashcardFromLibraryShortcut`

### W34 · Nguồn xem ngoài

- PARTIAL: Kiểm danh sách đích, lọc theo cấp, tìm không có kết quả, xóa bộ lọc và quay lại câu cũ khi hệ thống giả từ chối mở liên kết. Chưa kiểm máy chủ đích hay chuyển sang trình duyệt thật.
- Mã: `MediaPracticeScreen`, `MediaLibrary`
- U: `mediaLinksAllowOnlyReviewedDestinations`
- S: `testW34WatchFiltersResetAndRejectedHandoffPreservesTheLesson`

### C25 · Đăng nhập kho riêng

- NOT_BUILT: Chưa có đăng nhập riêng trên iPhone; không gán dữ liệu tài khoản thật vào bản thử.
- Mã: —
- U: —
- S: —

### C26 · Kho MP3 riêng

- NOT_BUILT: Chưa có phiên riêng để kiểm bộ lọc, số tệp và phát âm thanh theo quyền. Bài từ vựng công việc không thay thế.
- Mã: —
- U: —
- S: —

### C27 · Kho văn bản riêng

- NOT_BUILT: Chưa tích hợp kho có phiên. Không thay bằng tài liệu cục bộ để tuyên bố đạt.
- Mã: —
- U: —
- S: —

### G04 · Bố cục và chữ lớn

- PARTIAL: AX3 Việt và Anh, xoay màn hình với thay đổi chưa lưu. Bộ so giao diện kiểm khung tab và tiêu đề, thao tác khi mở bàn phím và xoay màn hình. Ảnh web và Simulator phải được đọc riêng; xanh không có nghĩa là giống. Không bao phủ toàn bộ cỡ chữ, sáng/tối hoặc iPhone iOS 17 nhỏ thật. Kiểm nhãn, thay câu và thao tác thông thường; không chứng minh phát thật hoặc VoiceOver. Kiểm đáp án và làm lại đúng bài hát. Tách việc mở phụ đề khỏi khởi chạy trình phát.
- Mã: `ReviewTransferScreen`, `StudyNavigation`, `SpeaklyWeb`, `SpeaklyLibraryHome`, `PracticeLessonChrome`
- U: —
- S: `testG04W02LargeTextEnglishBackupPreviewRemainsReachable`, `testG04W02LargeTextVietnameseBackupSurvivesRotation`, `testFilmChangesCueWithoutMixingItsTranscriptOrTranslation`, `testSongClozeExplainsMistakesAndResetKeepsTheSameSong`, `testCaptionsEntryIsSeparateFromStartingTheYouTubePlayer`, `testFourTabsShareOneNavigationBarAndKeepTheirHeadings`, `testAssistantKeyboardAndRotationKeepActionsAndSentenceReachable`

### G05 · VoiceOver và trợ năng

- DEVICE: Truy vấn nhãn tự động không đo thứ tự đọc, tiêu điểm, độ tương phản hoặc thao tác bằng VoiceOver thật. Kiểm nhãn, thay câu và thao tác thông thường; không chứng minh phát thật hoặc VoiceOver. Kiểm đáp án và làm lại đúng bài hát.
- Mã: `StudyNavigation`
- U: —
- S: `testFilmChangesCueWithoutMixingItsTranscriptOrTranslation`, `testSongClozeExplainsMistakesAndResetKeepsTheSameSong`

### G06 · Toàn chuỗi học và khôi phục

- PARTIAL: Các đoạn trong chuỗi chạy riêng. Chưa chứng minh một lượt liền mạch qua nâng cấp, đổi tài khoản hoặc hai máy.
- Mã: `SpeaklyApp`, `ReviewTransferScreen`
- U: `interruptedReviewSnapshotPublishesOnlyWholeGenerations`, `bookmarksAndGradesSurviveReopeningAcrossTabs`
- S: `testOfflineLoopAndResume`, `testBookmarkReviewAndTransferEntry`, `testW06W07BackupPreviewCancelThenSelectiveRestoreAndExport`, `testReminderWaitsForProtectedPreviewAndEntersReview`

### G07 · Báo cáo lỗi có chọn lọc

- PARTIAL: Kiểm dữ liệu cho phép và xóa danh sách. Không công khai nhật ký hoặc suy ra dịch vụ báo lỗi thực đã bật. Từ chối mic giả → xem mã lỗi → xóa, không mở trình chia sẻ.
- Mã: `SupportReport`, `SupportPanel`, `MetricReports`
- U: `metricKitReportsUseClosedSupportCodes`, `supportPreviewCannotIncludeUnknownErrorFields`, `supportHistorySurvivesRelaunchAndNotesOnlyForegroundEnds`, `supportListIsBoundedAndCanBeCleared`
- S: `testG07LocalReportShowsOnlySafeDetailsAndCanBeClearedWithoutSharing`

### G08 · Hiệu năng

- PARTIAL: Đo CPU với tập mẫu, không suy ra độ trễ, pin hoặc bộ nhớ trên iPhone thật.
- Mã: `ReviewSearch`, `LocalStudyDocuments`
- U: `largeBackupSearchUsesOneOffUIIndexAndReturnsAPageOfStableHits`, `studyPreindexSearchPreservesStableOrderingAndAllSixFieldsAtCapacity`
- S: —

### G09 · Riêng tư và quyền phân phối

- STATIC: Kiểm hợp đồng gói, quyền và tài nguyên riêng. Vẫn cần xét giấy phép, bảng khai và bản ký trước phân phối.
- Mã: `SpeaklyApp`
- U: —
- S: —
