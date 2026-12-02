/*=========================================================================
 This file is part of the Horos Project (www.horosproject.org)

 Horos is free software: you can redistribute it and/or modify
 it under the terms of the GNU Lesser General Public License as published by
 the Free Software Foundation, version 3 of the License.

 Horos is distributed in the hope that it will be useful, but
 WITHOUT ANY WARRANTY EXPRESS OR IMPLIED, INCLUDING ANY WARRANTY OF
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE OR USE. See the
 GNU Lesser General Public License for more details.

 You should have received a copy of the GNU Lesser General Public License
 along with Horos. If not, see http://www.gnu.org/licenses/lgpl.html
 ============================================================================*/

#import <Cocoa/Cocoa.h>

@class BrowserController;

NS_ASSUME_NONNULL_BEGIN

/**
 * Mounts a native macOS SwiftUI quick-filter and workstation command bar
 * (search, modality filter pills, date interval picker, Quick View, DICOMweb, Settings)
 * onto the Study Database Browser window while keeping Core Data & MyOutlineView intact.
 */
@interface HorosBrowserSwiftUIChrome : NSObject

+ (void)installOnBrowser:(BrowserController *)browser;

@end

NS_ASSUME_NONNULL_END
