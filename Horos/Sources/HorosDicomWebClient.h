//
//  HorosDicomWebClient.h
//  Horos
//
//  Native DICOMweb client (QIDO-RS, WADO-RS, STOW-RS).
//

#import <Cocoa/Cocoa.h>

@interface HorosDicomWebStudy : NSObject
@property (nonatomic, copy) NSString *patientName;
@property (nonatomic, copy) NSString *patientID;
@property (nonatomic, copy) NSString *studyInstanceUID;
@property (nonatomic, copy) NSString *studyDate;
@property (nonatomic, copy) NSString *studyDescription;
@property (nonatomic, copy) NSString *accessionNumber;
@property (nonatomic, copy) NSArray *modalities;
@property (nonatomic, assign) NSInteger seriesCount;
@property (nonatomic, assign) NSInteger instanceCount;
@end

@interface HorosDicomWebSeries : NSObject
@property (nonatomic, copy) NSString *studyInstanceUID;
@property (nonatomic, copy) NSString *seriesInstanceUID;
@property (nonatomic, copy) NSString *seriesDescription;
@property (nonatomic, copy) NSString *modality;
@property (nonatomic, assign) NSInteger seriesNumber;
@property (nonatomic, assign) NSInteger instanceCount;
@end

@interface HorosDicomWebClient : NSObject

@property (nonatomic, copy) NSString *baseURL;
@property (nonatomic, copy) NSString *username;
@property (nonatomic, copy) NSString *password;
@property (nonatomic, copy) NSString *bearerToken;
@property (nonatomic, assign) NSTimeInterval timeout;

+ (HorosDicomWebClient *)clientFromUserDefaults;
- (void)saveToUserDefaults;

- (void)testConnectionWithCompletion:(void (^)(BOOL ok, NSString *message))completion;

// QIDO-RS
- (void)searchStudiesWithPatientName:(NSString *)patientName
                           patientID:(NSString *)patientID
                            modality:(NSString *)modality
                          completion:(void (^)(NSArray *studies, NSError *error))completion;

- (void)searchSeriesForStudyUID:(NSString *)studyUID
                     completion:(void (^)(NSArray *seriesList, NSError *error))completion;

// WADO-RS
- (void)retrieveSeriesForStudyUID:(NSString *)studyUID
                        seriesUID:(NSString *)seriesUID
                      toDirectory:(NSString *)directory
                       completion:(void (^)(NSArray *downloadedPaths, NSError *error))completion;

// STOW-RS
- (void)storeDICOMFilesAtPaths:(NSArray *)filePaths
                    completion:(void (^)(BOOL success, NSString *summary, NSError *error))completion;

@end
