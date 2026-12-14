<?php

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

/** Corpo do POST /api/lists/{id}/share */
final class ShareListRequest
{
    public function __construct(
        #[Assert\NotBlank(message: 'O e-mail é obrigatório.')]
        #[Assert\Email(message: 'E-mail inválido.')]
        public readonly string $email = '',
    ) {
    }
}
