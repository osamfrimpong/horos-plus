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

@class ViewerController;

NS_ASSUME_NONNULL_BEGIN

/**
 * Native macOS SwiftUI 2D Viewer Inspector panel providing live controls for
 * stack/cine playback, Window/Level presets, CLUT/Opacity LUTs, image orientation,
 * active mouse tools, and clinical panel shortcuts without interfering with OpenGL rendering.
 */
@interface HorosViewerInspectorController : NSWindowController

+ (instancetype)sharedInspector;

- (void)showInspectorForViewer:(nullable ViewerController *)viewer;
- (void)toggleInspectorForViewer:(nullable ViewerController *)viewer;
- (void)syncFromViewer;

@end

NS_ASSUME_NONNULL_END
