#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Esegue il blocco. Se dentro parte un'eccezione Objective-C (AVFoundation le lancia per le
/// combinazioni di impostazioni che un certo telefono non regge) la ferma e ne restituisce il motivo.
FOUNDATION_EXPORT NSString * _Nullable RLTentare(NS_NOESCAPE void (^blocco)(void));

NS_ASSUME_NONNULL_END
